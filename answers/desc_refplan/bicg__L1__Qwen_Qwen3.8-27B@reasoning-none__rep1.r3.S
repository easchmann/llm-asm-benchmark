    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V ABI:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # 8(%rsp) was r; now after 7 pushes, r is at 8(%rsp)+56 = 64(%rsp)
    movq    64(%rsp), %r10          # r10 = r

    movq    %rdx, %r12              # r12 = A base
    movq    %rcx, %r13              # r13 = s
    movq    %r8,  %r14              # r14 = q
    movq    %r9,  %r15              # r15 = p
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %rbx              # rbx = n (row counter)

    # Clear s to zero
    # Vector part: clear 4 doubles at a time
    movq    %r11, %rax
    andq    $-4, %rax               # rax = m & -4
    xorq    %rcx, %rcx              # rcx = 0 (column index)
    cmpq    $0, %rax
    jle     .Lclear_s_vec_done
.Lclear_s_vec_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lclear_s_vec_loop
.Lclear_s_vec_done:

    # Scalar tail for clearing s
    cmpq    %r11, %rcx
    jge     .Lclear_s_all_done
.Lclear_s_scalar_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jl      .Lclear_s_scalar_loop
.Lclear_s_all_done:

    # Main loop over rows
    cmpq    $0, %rbx
    jle     .Lall_done

    # r12 = A base, r13 = s, r14 = q, r15 = p, r10 = r, r11 = m
    # rbx = row counter

.Louter_loop:
    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Compute m & -4 for vector bounds
    movq    %r11, %rax
    andq    $-4, %rax               # rax = m & -4
    cmpq    $0, %rax
    jle     .Lvec_done

    xorq    %rcx, %rcx              # rcx = 0 (column index)
.Linner_vec:
    # Load A[i][j..j+3]
    vmovupd (%r12,%rcx,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r15,%rcx,8), %ymm5
    # ymm2 += A * p
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4    # ymm4 = A * r[i] (ymm4 was already A*p, but we need A*r[i])
    # Wait, ymm4 was A*p after vmulpd. We need A again. Let me reload.
    # Actually, let me redo this properly.

    # Let me reload A for the s update
    # We already used ymm4 for A*p, so we need A again
    vmovupd (%r12,%rcx,8), %ymm6    # ymm6 = A
    vmulpd  %ymm3, %ymm6, %ymm6     # ymm6 = A * r[i]
    vmovupd (%r13,%rcx,8), %ymm7    # ymm7 = s[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7     # ymm7 += A * r[i]
    vmovupd %ymm7, (%r13,%rcx,8)    # store back

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Linner_vec
.Lvec_done:

    # Scalar tail: j from (m & -4) to m-1
    movq    %r11, %rax
    andq    $-4, %rax               # rax = m & -4
    cmpq    %r11, %rax
    jge     .Lscalar_done

.Linner_scalar:
    # Load A[i][j]
    vmovsd  (%r12,%rax,8), %xmm4
    # Load p[j]
    vmovsd  (%r15,%rax,8), %xmm5
    # sum += A * p
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, %xmm4, %xmm4    # xmm4 = A * r[i]
    vmovsd  (%r13,%rax,8), %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rax,8)

    addq    $1, %rax
    cmpq    %r11, %rax
    jl      .Linner_scalar
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    vpermilpd $0x11, %ymm2, %ymm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)

    # Advance pointers
    # A advances by 8*m
    leaq    (%r12,%r11,8), %r12
    addq    $8, %r10                # next r element
    addq    $8, %r14                # next q element
    decq    %rbx
    jnz     .Louter_loop

.Lall_done:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
