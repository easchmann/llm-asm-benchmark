.globl trmm
.text
trmm:
    # args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r8          # m
    movq    %rsi, %r9          # n
    movq    %rdx, %r10         # A
    movq    %rcx, %r11         # B

    vbroadcastsd %xmm0, %ymm15 # broadcasted alpha for scaling

    leaq    -1(%r8), %r12      # i = m-1
.Lrow_loop:
    cmpq    $0, %r12
    jl      .Lrestore

    # pointer to row i of B
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # Bi = B + i*n

    # inner loop over k = i+1 .. m-1
    leaq    1(%r12), %r14         # k = i+1
.Lk_loop:
    cmpq    %r8, %r14
    jge     .Lk_done

    # A[k*m + i]
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    vmovsd  (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # broadcast A[k][i]

    # Bk = B + k*n
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbx    # Bk pointer

    xorq    %rcx, %rcx             # j = 0
.Lj_vec:
    movq    %r9, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar_setup

    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lj_vec

.Lj_scalar_setup:
    cmpq    %r9, %rcx
    jge     .Lk_next

.Lj_scalar:
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r13,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Lj_scalar

.Lk_next:
    incq    %r14
    jmp     .Lk_loop

.Lk_done:
    # scale row i by alpha
    xorq    %rcx, %rcx
.Lscale_vec:
    movq    %r9, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lscale_scalar_setup

    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_scalar_setup:
    cmpq    %r9, %rcx
    jge     .Lrow_next

.Lscale_scalar:
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Lscale_scalar

.Lrow_next:
    decq    %r12
    jmp     .Lrow_loop

.Lrestore:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret
