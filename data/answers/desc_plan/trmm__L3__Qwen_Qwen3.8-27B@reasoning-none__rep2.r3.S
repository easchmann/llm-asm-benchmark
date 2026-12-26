# trmm.s
# void trmm(long m, long n, double alpha, const double *A, double *B)
# x86-64 Linux, System V calling convention
# Uses SSE2, AVX, AVX2

.text
.globl trmm
.p2align 4

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp           # 32 bytes for ymm6, ymm7
    vmovapd %ymm6, 16(%rsp)
    vmovapd %ymm7, 32(%rsp)

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rcx = A
    # %r8  = B

    # Save arguments to callee-saved registers
    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B

    # alpha is in %xmm0, broadcast to %ymm3
    vmovddup %ymm3, %xmm0     # ymm3 = [alpha, alpha, alpha, alpha]

    # Check for trivial cases
    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = m * 8 (stride of A in bytes)
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11        # r11 = n * 8 (stride of B in bytes)

    # Outer loop over rows i = 0 to m-1
    xorq    %rcx, %rcx        # rcx = i

.L_i_loop:
    cmpq    %r14, %rcx
    jge     .L_done

    # Compute number of vector chunks (4 doubles each)
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8         # r8 = n / 4
    xorq    %r9, %r9          # r9 = j_chunk

.L_j_loop:
    cmpq    %r8, %r9
    jge     .L_rem

    # j_offset in bytes = r9 * 32
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %rbx        # rbx = j_byte_offset

    # Compute &B[i][j_offset]
    movq    %rcx, %rax
    imulq   %r11, %rax        # rax = i * stride_B
    addq    %rbx, %rax        # rax = i * stride_B + j_byte_offset
    leaq    (%r13, %rax), %rax # rax = &B[i][j_offset]
    vmovapd (%rax), %ymm0     # ymm0 = B[i][j_offset ... j_offset+3]
    movq    %rax, %rbx         # rbx = save &B[i][j_offset] for store

    # Initialize k loop: k starts at i+1
    leaq    1(%rcx), %r9      # r9 = i + 1
    cmpq    %r14, %r9
    jge     .L_store

    # Compute &A[k][i] for k = i+1
    movq    %r9, %rax
    imulq   %r10, %rax        # rax = k * stride_A
    movq    %rcx, %rdx
    shlq    $3, %rdx          # rdx = i * 8
    addq    %rdx, %rax        # rax = k * stride_A + i * 8
    leaq    (%r12, %rax), %rax # rax = &A[k][i]

    # Compute &B[k][j_offset] for k = i+1
    movq    %r9, %rdx
    imulq   %r11, %rdx        # rdx = k * stride_B
    addq    %rbx, %rdx        # rdx = k * stride_B + j_byte_offset
    leaq    (%r13, %rdx), %rdx # rdx = &B[k][j_offset]

.L_k_loop:
    vmovddup (%rax), %ymm2    # ymm2 = [A[k][i], A[k][i], A[k][i], A[k][i]]
    vmovapd  (%rdx), %ymm1    # ymm1 = B[k][j_offset ... j_offset+3]
    vmulpd   %ymm2, %ymm1, %ymm1 # ymm1 = A[k][i] * B[k][j_offset ...]
    vaddpd   %ymm1, %ymm0, %ymm0 # ymm0 += ymm1
    addq     %r10, %rax       # A pointer += stride_A
    addq     %r11, %rdx       # B pointer += stride_B
    incq     %r9
    cmpq     %r14, %r9
    jl       .L_k_loop

.L_store:
    vmulpd   %ymm3, %ymm0, %ymm0 # ymm0 = alpha * ymm0
    vmovapd  %ymm0, (%rbx)       # Store back to B[i][j_offset]
    incq     %r9
    jmp      .L_j_loop

.L_rem:
    # Handle remainder columns
    # j starts at (n/4) * 4
    movq    %r8, %rax
    shlq    $2, %rax
    movq    %rax, %r9           # r9 = j (column index)

.L_rem_loop:
    cmpq    %r15, %r9
    jge     .L_next_i

    # j_byte = r9 * 8
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, %rbx          # rbx = j_byte

    # Compute &B[i][j]
    movq    %rcx, %rdx
    imulq   %r11, %rdx          # rdx = i * stride_B
    addq    %rbx, %rdx          # rdx = i * stride_B + j_byte
    leaq    (%r13, %rdx), %rdx  # rdx = &B[i][j]
    movsd   (%rdx), %xmm0       # xmm0 = B[i][j]

    # Initialize k loop for remainder
    leaq    1(%rcx), %r10
    cmpq    %r14, %r10
    jge     .L_end_k_rem

.L_k_rem:
    # Compute &A[k][i]
    movq    %r10, %rax
    imulq   %r14, %rax          # rax = k * m
    addq    %rcx, %rax          # rax = k * m + i
    leaq    (%r12, %rax, 8), %rax # rax = &A[k][i]

    # Compute &B[k][j]
    movq    %r10, %rdx
    imulq   %r15, %rdx          # rdx = k * n
    addq    %r9, %rdx           # rdx = k * n + j
    leaq    (%r13, %rdx, 8), %rdx # rdx = &B[k][j]

    movsd   (%rax), %xmm1       # xmm1 = A[k][i]
    mulsd   (%rdx), %xmm1       # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0        # xmm0 += xmm1

    incq    %r10
    cmpq    %r14, %r10
    jl      .L_k_rem

.L_end_k_rem:
    # Need to multiply by alpha. alpha is in ymm3, but we need it as scalar in xmm.
    # We can just use the scalar part. But ymm3 is 256-bit.
    # Let's use a temporary or just load alpha from stack again?
    # No, we saved alpha in ymm3. 
    # To use it as scalar multiply, we can extract xmm3? No, xmm3 is lower part of ymm3.
    # vmovapd %ymm3, %xmm3 would work if we just want the lower part.
    # But simpler: we can just multiply xmm0 by the scalar alpha.
    # We didn't keep alpha in a separate scalar register.
    # Let's move alpha from ymm3 to a temporary?
    # Actually, mulsd takes a memory operand or xmm.
    # We can do: vmovsd %ymm3, %xmm1 (takes lower 64 bits of ymm3)
    vmovsd %ymm3, %xmm1
    mulsd  %xmm1, %xmm0        # xmm0 = alpha * xmm0
    movsd  %xmm0, (%rdx)       # Store to B[i][j]

    incq    %r9
    jmp     .L_rem_loop

.L_next_i:
    incq    %rcx
    jmp     .L_i_loop

.L_done:
    vzeroupper
    vmovapd 32(%rsp), %ymm7
    vmovapd 16(%rsp), %ymm6
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
