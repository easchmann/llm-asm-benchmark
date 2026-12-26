.text
.global trmv
.type trmv, @function
trmv:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    test    %rdi, %rdi
    je      .L_return

    xor     %rax, %rax                # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0       # zero accumulator

.L_outer_loop:
    # y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    # We compute this with 4-way unrolling using YMM registers (4 doubles per YMM)
    vxorpd  %ymm1, %ymm1, %ymm1       # partial sum 0
    vxorpd  %ymm2, %ymm2, %ymm2       # partial sum 1
    vxorpd  %ymm3, %ymm3, %ymm3       # partial sum 2
    vxorpd  %ymm4, %ymm4, %ymm4       # partial sum 3

    lea     (%rsi,%rax,8), %r8        # r8 = &L[i*n]
    xor     %r9, %r9                  # j = 0

    # i in rax, n in rdi
    cmp     %rax, %rdi
    jbe     .L_store_result           # if i >= n, exit (should not happen here)

    # Calculate number of full 16-element chunks (4 YMM = 16 doubles)
    mov     %rax, %r10
    shr     $4, %r10                  # r10 = i / 16
    test    %r10, %r10
    je      .L_inner_remainder

.L_inner_vector_loop:
    # Load 4 YMM from L (row i, columns j..j+15)
    vmovupd (%r8,%r9,8), %ymm5
    vmovupd 32(%r8,%r9,8), %ymm6
    vmovupd 64(%r8,%r9,8), %ymm7
    vmovupd 96(%r8,%r9,8), %ymm8

    # Load 4 YMM from x (columns j..j+15)
    vmovupd (%rdx,%r9,8), %ymm9
    vmovupd 32(%rdx,%r9,8), %ymm10
    vmovupd 64(%rdx,%r9,8), %ymm11
    vmovupd 96(%rdx,%r9,8), %ymm12

    # Multiply and accumulate
    vfmadd231pd %ymm9,  %ymm5, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3
    vfmadd231pd %ymm12, %ymm8, %ymm4

    add     $16, %r9
    dec     %r10
    jne     .L_inner_vector_loop

.L_inner_remainder:
    # Handle remaining elements (j < i+1, but we only compute up to i)
    # Remaining count: (i+1) - j
    lea     1(%rax), %r10             # r10 = i+1
    sub     %r9, %r10                 # r10 = remaining elements
    jle     .L_reduce_sums

    # Process remainder in chunks of 4 (YMM) then 2 (XMM) then 1
    cmp     $4, %r10
    jl      .L_remainder_xmm

.L_remainder_ymm_loop:
    vmovupd (%r8,%r9,8), %ymm5
    vmovupd (%rdx,%r9,8), %ymm9
    vfmadd231pd %ymm9, %ymm5, %ymm1
    add     $4, %r9
    sub     $4, %r10
    cmp     $4, %r10
    jge     .L_remainder_ymm_loop

.L_remainder_xmm:
    cmp     $2, %r10
    jl      .L_remainder_scalar

    vmovupd (%r8,%r9,8), %xmm5
    vmovupd (%rdx,%r9,8), %xmm9
    vfmadd231pd %xmm9, %xmm5, %xmm1
    add     $2, %r9
    sub     $2, %r10

.L_remainder_scalar:
    test    %r10, %r10
    je      .L_reduce_sums

    vmovsd  (%r8,%r9,8), %xmm5
    vmovsd  (%rdx,%r9,8), %xmm9
    vmulsd  %xmm9, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.L_reduce_sums:
    # Horizontal add of ymm1, ymm2, ymm3, ymm4
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # Horizontal add within ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store result
    vmovsd  %xmm1, (%rcx,%rax,8)

.L_store_result:
    inc     %rax
    cmp     %rax, %rdi
    jne     .L_outer_loop

.L_return:
    vzeroupper
    ret
.size trmv, .-trmv
