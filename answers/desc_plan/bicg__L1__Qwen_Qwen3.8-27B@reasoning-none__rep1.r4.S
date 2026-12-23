    .text
    .globl bicg
bicg:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Load r from stack
    # After pushing 5 callee-saved registers (40 bytes)
    # Original rsp is at (%rsp + 40). r is at original_rsp + 8 = (%rsp + 48)
    movq    48(%rsp), %rbx      # r

    # Save arguments
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r9, %r10           # p
    movq    %r8, %r11           # q

    # ---- Zero s: m doubles ----
    # Compute number of full AVX vectors (4 doubles each)
    movq    %r12, %rax
    shrq    $2, %rax            # %rax = m / 4 (vector count)
    movq    %r12, %rcx
    andq    $3, %rcx            # %rcx = m % 4 (remainder)

    # Create zero YMM register
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector zero store loop for s
    xorq    %rdx, %rdx          # k = 0
.Lzero_loop:
    cmpq    %rax, %rdx
    jge     .Lzero_end
    vmovupd %ymm2, 32*(%r15, %rdx)  # Store 4 zeros at s + k*32
    incq    %rdx
    jmp     .Lzero_loop
.Lzero_end:

    # Handle remainder elements
    leaq    32*(%r15, %rax), %rdx  # %rdx = &s[(m/4)*4]
.Lzero_rem:
    testq   %rcx, %rcx
    jz      .Lzero_done
    movsd   .LC0, (%rdx)       # Use constant for 0.0
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lzero_rem
.Lzero_done:

    # ---- Main outer loop over i (0 to n-1) ----
    xorq    %rax, %rax          # i = 0
.Louter:
    cmpq    %r13, %rax
    jge     .Lmain_done

    # Load r[i] into %xmm1
    movsd   8*(%rbx, %rax), %xmm1

    # Compute row_A address: A + i*m*8
    movq    %r12, %rdx
    imulq   %rax, %rdx          # %rdx = i * m
    leaq    8*(%r14, %rdx), %rdx  # %rdx = &A[i*m]

    # Initialize vector q accumulator %ymm0 to 0
    vpxor   %ymm0, %ymm0, %ymm0

    # Compute m_vec and m_rem for inner loop
    movq    %r12, %rcx
    shrq    $2, %rcx            # %rcx = m / 4
    movq    %r12, %r8
    andq    $3, %r8             # %r8 = m % 4

    # Vector inner loop over k (0 to m/4 - 1)
    xorq    %r9, %r9            # k = 0
.Lvec_inner:
    cmpq    %rcx, %r9
    jge     .Lvec_end

    # Load A_vec, p_vec, s_vec
    vmovupd 32*(%rdx, %r9), %ymm2
    vmovupd 32*(%r10, %r9), %ymm3
    vmovupd 32*(%r15, %r9), %ymm4

    # temp1 = A * p
    vmulpd  %ymm3, %ymm2, %ymm5
    # qacc += temp1
    vaddpd  %ymm5, %ymm0, %ymm0

    # temp2 = A * r_val (broadcast r_val)
    vbroadcastsd %xmm1, %ymm6
    vmulpd  %ymm6, %ymm2, %ymm6
    # s += temp2
    vaddpd  %ymm6, %ymm4, %ymm4

    # Store s
    vmovupd %ymm4, 32*(%r15, %r9)

    incq    %r9
    jmp     .Lvec_inner
.Lvec_end:

    # Reduce %ymm0 to scalar in %xmm0
    # %ymm0 = [a0, a1, a2, a3]
    # We want sum = a0 + a1 + a2 + a3
    # Step 1: %xmm3 = upper 128 bits of ymm0 = [a2, a3]
    vextractf128 $1, %ymm0, %xmm3
    # Step 2: %xmm0 = [a0+a2, a1+a3]
    vaddpd  %xmm3, %xmm0, %xmm0
    # Step 3: Shuffle to get [a1+a3, a0+a2] in %xmm1
    shufpd  $1, %xmm0, %xmm1
    # Step 4: Add: %xmm0 = (a0+a2) + (a1+a3)
    addsd   %xmm1, %xmm0, %xmm0

    # Scalar remainder loop
    # Compute base addresses for remainder
    # We need A_base = &A[i*m + (m/4)*4]
    # But %rdx was modified? No, %rdx still holds &A[i*m] from before the vector loop.
    # Wait, in the vector loop we didn't modify %rdx. Good.
    # So A_rem_base = %rdx + (m/4)*32
    # p_rem_base = %r10 + (m/4)*32
    # s_rem_base = %r15 + (m/4)*32
    
    # We have %rcx = m/4, %r8 = m%4
    leaq    32*(%rdx, %rcx), %rdx  # %rdx = &A[i*m + (m/4)*4]
    leaq    32*(%r10, %rcx), %r9   # %r9 = &p[(m/4)*4]
    leaq    32*(%r15, %rcx), %rcx  # %rcx = &s[(m/4)*4]
    movq    %r8, %r14             # %r14 = m_rem (counter)

.Lrem_loop:
    testq   %r14, %r14
    jz      .Lrem_done

    # Load A[i][j]
    movsd   (%rdx), %xmm2
    # Load p[j]
    movsd   (%r9), %xmm3
    # q_acc += A * p
    vmulsd  %xmm3, %xmm2, %xmm2
    addsd   %xmm2, %xmm0, %xmm0
    # Load s[j]
    movsd   (%rcx), %xmm4
    # s[j] += r_val * A[i][j]
    # r_val is in %xmm1 (still valid, we didn't clobber it in reduction? 
    # In reduction we used %xmm3, %xmm0, %xmm1. 
    # shufpd $1, %xmm0, %xmm1 overwrites %xmm1.
    # So we need to reload r_val or save it earlier.
    # Let's save r_val in a different register, say %xmm4? No, %xmm4 is used.
    # Better: save r_val in %xmm5? But %xmm5 is used in vec loop.
    # Let's just reload it from memory. It's cheap.
    movsd   8*(%rbx, %rax), %xmm1
    vmulsd  %xmm1, %xmm2, %xmm5   # %xmm5 = r_val * A
    addsd   %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%rcx)

    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    decq    %r14
    jmp     .Lrem_loop
.Lrem_done:

    # Store q[i] = %xmm0
    movsd   %xmm0, 8*(%r11, %rax)

    incq    %rax
    jmp     .Louter
.Lmain_done:

    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .section .rodata
.LC0:
    .value .LC0, 0.0
