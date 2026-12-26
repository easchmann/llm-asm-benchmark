# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# System V AMD64 ABI:
# %rdi = m
# %rsi = n
# %rdx = A
# %rcx = s
# %r8  = q
# %r9  = p
# (%rsp+8) = r

    .text
    .globl bicg
bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Load r from stack
    # After pushing rbp (8) + 5 callee-saved (40) = 48 bytes
    # Original rsp is at (%rsp + 48). r is at original_rsp + 8 = (%rsp + 56)
    movq    56(%rsp), %rbx

    # Save arguments to callee-saved registers
    movq    %rdi, %r12    # m
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # s
    movq    %r9, %r10     # p
    movq    %r8, %r11     # q

    # ---- Zero s: m doubles ----
    # Compute m_vec and m_rem
    movq    %r12, %rax
    shrq    $2, %rax          # %rax = m_vec
    movq    %r12, %rcx
    andq    $3, %rcx          # %rcx = m_rem

    # Create a YMM zero register: %ymm2
    vpxor   %xmm2, %xmm2, %ymm2   # This zeros the entire YMM register

    # Vector zero store loop for s
    xorq    %rdx, %rdx              # k = 0
.Lzero_loop:
    cmpq    %rax, %rdx
    jge     .Lzero_end
    vmovupd %ymm2, (%r15, %rdx, 32) # Store 4 zeros at s + k*32
    incq    %rdx
    jmp     .Lzero_loop
.Lzero_end:
    # Handle remainder
    leaq    (%r15, %rax, 32), %rdx  # %rdx = &s[m_vec*4]
.Lzero_rem:
    testq   %rcx, %rcx
    jz      .Lzero_done
    movsd   $0.0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lzero_rem
.Lzero_done:

    # ---- Main outer loop over i (0 to n-1) ----
    xorq    %rax, %rax              # i = 0
.Louter:
    cmpq    %r13, %rax
    jge     .Lmain_done

    # Load r[i] into %xmm1
    movsd   (%rbx, %rax, 8), %xmm1

    # Compute row_A address: A + i*m*8
    movq    %r12, %rdx
    imulq   %rax, %rdx              # %rdx = i * m
    leaq    (%r14, %rdx, 8), %rdx   # %rdx = &A[i*m]

    # Initialize vector q accumulator %ymm0 to 0
    vpxor   %xmm0, %xmm0, %ymm0

    # Compute m_vec and m_rem for the inner loop
    movq    %r12, %rcx
    shrq    $2, %rcx                # %rcx = m_vec
    movq    %r12, %r8
    andq    $3, %r8                 # %r8 = m_rem

    # Vector inner loop over k (0 to m_vec-1)
    xorq    %r9, %r9                # k = 0
.Lvec_inner:
    cmpq    %rcx, %r9
    jge     .Lvec_end

    # Load A_vec, p_vec, s_vec
    vmovupd (%rdx, %r9, 32), %ymm2
    vmovupd (%r10, %r9, 32), %ymm3
    vmovupd (%r15, %r9, 32), %ymm4

    # temp1 = A * p
    vmulpd  %ymm3, %ymm2, %ymm5
    # qacc += temp1
    vaddpd  %ymm5, %ymm0, %ymm0

    # temp2 = A * r_val
    vbroadcastsd %xmm1, %ymm6       # %ymm6 = r_val in all 4 lanes
    vmulpd  %ymm6, %ymm2, %ymm6     # %ymm6 = A * r_val
    # s += temp2
    vaddpd  %ymm6, %ymm4, %ymm4

    # Store s
    vmovupd %ymm4, (%r15, %r9, 32)

    incq    %r9
    jmp     .Lvec_inner
.Lvec_end:

    # Reduce %ymm0 to scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0     # %xmm0 = [d0+d2, d1+d3, d2, d3]
    shufpd  $5, %xmm0, %xmm1        # %xmm1 = [d1+d3, d0+d2, d1+d3, d0+d2]
    vaddsd  %xmm1, %xmm0, %xmm0     # %xmm0 = total sum

    # Scalar remainder loop
    # Compute base addresses for remainder
    leaq    (%rdx, %rcx, 32), %rdx  # %rdx = &A[i*m + m_vec*4]
    leaq    (%r10, %rcx, 32), %r9   # %r9 = &p[m_vec*4]
    leaq    (%r15, %rcx, 32), %rcx  # %rcx = &s[m_vec*4]
    movq    %r8, %rax               # %rax = m_rem

.Lrem_loop:
    testq   %rax, %rax
    jz      .Lrem_done
    # Load A[i][j]
    movsd   (%rdx), %xmm2
    # Load p[j]
    movsd   (%r9), %xmm3
    # q_acc += A * p
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # Load s[j]
    movsd   (%rcx), %xmm4
    # s[j] += r_val * A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm5     # %xmm5 = r_val * A
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    decq    %rax
    jmp     .Lrem_loop
.Lrem_done:

    # Store q[i] = %xmm0
    # i is in %rax? No, we overwrote %rax. Let's reload i.
    # Actually, we need to preserve i. Let's use %rbp or another register.
    # Let's restructure: use %r15 for s, but we need i.
    # Let's use %r11 for q, and keep i in a register we don't overwrite.
    # I'll use %rbx for i? No, %rbx is r.
    # Let's use %r10? No, that's p.
    # Let's just reload i from the outer loop. We can use %r15? No.
    # Let's change: use %r8 for i in the outer loop? No.
    # Let's just store i in %r15 temporarily? No.
    # Actually, I can just use the fact that the outer loop counter is in %rax at the start.
    # Let's save it before the remainder loop.
    
    # Wait, I overwrote %rax. Let's fix this by using a different register for the remainder count.
    # Let's redo the remainder loop with %r9 as the counter.

    # Actually, let's just store q[i] before the remainder loop? No, we need the final value.
    # Let's just save i to the stack or use a register we don't touch.
    # Let's use %r14? No, that's A.
    # Let's use %rbp? We have it.
    
    # Let's restart the main loop with better register allocation.
    
    .Lmain_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

# Actually, the previous attempt had register allocation issues. Let me rewrite cleanly.

bicg_fixed:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    56(%rsp), %rbx
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r9, %r10
    movq    %r8, %r11

    # Zero s
    movq    %r12, %rax
    shrq    $2, %rax
    movq    %r12, %rcx
    andq    $3, %rcx
    vpxor   %xmm2, %xmm2, %ymm2
    xorq    %rdx, %rdx
.Lzero_loop2:
    cmpq    %rax, %rdx
    jge     .Lzero_end2
    vmovupd %ymm2, (%r15, %rdx, 32)
    incq    %rdx
    jmp     .Lzero_loop2
.Lzero_end2:
    leaq    (%r15, %rax, 32), %rdx
.Lzero_rem2:
    testq   %rcx, %rcx
    jz      .Lzero_done2
    movsd   $0.0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lzero_rem2
.Lzero_done2:

    # Main loop
    xorq    %rax, %rax
.Louter2:
    cmpq    %r13, %rax
    jge     .Lmain_done2
    # i = %rax
    movsd   (%rbx, %rax, 8), %xmm1
    movq    %r12, %rdx
    imulq   %rax, %rdx
    leaq    (%r14, %rdx, 8), %rdx
    vpxor   %xmm0, %xmm0, %ymm0
    movq    %r12, %rcx
    shrq    $2, %rcx
    movq    %r12, %r8
    andq    $3, %r8
    xorq    %r9, %r9
.Lvec_inner2:
    cmpq    %rcx, %r9
    jge     .Lvec_end2
    vmovupd (%rdx, %r9, 32), %ymm2
    vmovupd (%r10, %r9, 32), %ymm3
    vmovupd (%r15, %r9, 32), %ymm4
    vmulpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vbroadcastsd %xmm1, %ymm6
    vmulpd  %ymm6, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r15, %r9, 32)
    incq    %r9
    jmp     .Lvec_inner2
.Lvec_end2:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    shufpd  $5, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rdx, %rcx, 32), %rdx
    leaq    (%r10, %rcx, 32), %r9
    leaq    (%r15, %rcx, 32), %rcx
    movq    %r8, %r14          # r14 = m_rem
.Lrem_loop2:
    testq   %r14, %r14
    jz      .Lrem_done2
    movsd   (%rdx), %xmm2
    movsd   (%r9), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   (%rcx), %xmm4
    vmulsd  %xmm1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    decq    %r14
    jmp     .Lrem_loop2
.Lrem_done2:
    # Store q[i]
    movsd   %xmm0, (%r11, %rax, 8)
    incq    %rax
    jmp     .Louter2
.Lmain_done2:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
