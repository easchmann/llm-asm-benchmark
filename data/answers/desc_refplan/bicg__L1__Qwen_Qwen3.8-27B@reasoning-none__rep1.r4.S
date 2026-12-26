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

    # After 7 pushes, the 7th arg r is at 8+56 = 64(%rsp)
    movq    64(%rsp), %r10          # r10 = r

    movq    %rdx, %r12              # r12 = A pointer (current row start)
    movq    %rcx, %r13              # r13 = s
    movq    %r8,  %r14              # r14 = q
    movq    %r9,  %r15              # r15 = p
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %rbx              # rbx = n (row counter)

    # ---- Clear s to zero ----
    # Vector part: clear 4 doubles at a time
    movq    %r11, %rax
    andq    $-4, %rax               # rax = m & ~3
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

    # ---- Main loop over rows ----
    cmpq    $0, %rbx
    jle     .Lall_done

.Louter_loop:
    # Load r[i] and broadcast to ymm
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Compute m & -4 for vector bounds
    movq    %r11, %rax
    andq    $-4, %rax               # rax = m & ~3

    # Vector inner loop
    xorq    %rcx, %rcx              # rcx = 0 (column index)
    cmpq    %rax, %rcx
    jge     .Linner_vec_done
.Linner_vec_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%r12,%rcx,8), %ymm4

    # Dot product: ymm2 += A * p
    vmovupd (%r15,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s update: s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5     # ymm5 = A * r[i]
    vmovupd (%r13,%rcx,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Linner_vec_loop
.Linner_vec_done:

    # Scalar tail: j from (m & ~3) to m-1
    cmpq    %r11, %rax
    jge     .Linner_scalar_done
.Linner_scalar_loop:
    # Load A[i][j]
    vmovsd  (%r12,%rax,8), %xmm4
    # Load p[j]
    vmovsd  (%r15,%rax,8), %xmm5
    # sum += A * p
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, %xmm4, %xmm6     # xmm6 = A * r[i]
    vmovsd  (%r13,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rax,8)

    addq    $1, %rax
    cmpq    %r11, %rax
    jl      .Linner_scalar_loop
.Linner_scalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2 has 4 doubles in lanes [3][2][1][0]
    vpermilpd $0x11, %ymm2, %ymm5   # swap pairs: [2][3][0][1]
    vaddpd  %ymm5, %ymm2, %ymm2     # [3+2][2+3][1+0][0+1]
    # Now just need to add the two halves of xmm0
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2

    # Store q[i]
    vmovsd  %xmm2, (%r14)

    # Advance pointers
    leaq    (%r12,%r11,8), %r12     # A += m*8
    addq    $8, %r10                # r += 8
    addq    $8, %r14                # q += 8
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
