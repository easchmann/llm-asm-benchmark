    .text
    .globl cg
    .type cg, @function

cg:
    # Save callee-saved registers (must preserve)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp

    # Reserve stack space for local variables
    sub     $80, %rsp

    # Store arguments in stack slots (rbp-relative)
    mov     %rdi, -8(%rbp)      # nx
    mov     %rsi, -16(%rbp)     # ny
    mov     %rdx, -24(%rbp)     # nz
    mov     %rcx, -32(%rbp)     # iters
    mov     %r8, -40(%rbp)      # b
    mov     %r9, -48(%rbp)      # x
    mov     16(%rbp), %rax      # work (first arg after the 6 register args)
    mov     %rax, -56(%rbp)

    # total = nx*ny*nz
    mov     -8(%rbp), %rax
    imul    -16(%rbp), %rax
    imul    -24(%rbp), %rax
    mov     %rax, -64(%rbp)

    # p = work
    mov     -56(%rbp), %r8
    # q = work + total
    mov     -56(%rbp), %r9
    mov     -64(%rbp), %rax
    lea     (%r9,%rax,8), %r9
    # r = work + 2*total
    mov     -56(%rbp), %r10
    mov     -64(%rbp), %rax
    lea     (%r10,%rax,8), %r10
    mov     -64(%rbp), %rax
    lea     (%r10,%rax,8), %r10

    # --- compute A(x) into q ---
    mov     -48(%rbp), %r15     # x pointer
    xor     %eax, %eax          # i
.Li:
    xor     %ecx, %ecx          # j
.Lj:
    xor     %edx, %edx          # k
.Lk:
    # index = (i*ny + j)*nz + k
    mov     %rax, %rsi
    imul    -16(%rbp), %rsi
    add     %rcx, %rsi
    imul    -24(%rbp), %rsi
    add     %rdx, %rsi

    # 6*x[idx]
    movsd   (%r15,%rsi,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1        # 2x
    addsd   %xmm0, %xmm1        # 3x
    addsd   %xmm0, %xmm1        # 4x
    addsd   %xmm0, %xmm1        # 5x
    addsd   %xmm0, %xmm1        # 6x
    movsd   %xmm1, %xmm2

    # subtract left (i>0)
    test    %rax, %rax
    jle     .skip_left
    mov     -24(%rbp), %rdi
    imul    -16(%rbp), %rdi     # ny*nz
    mov     %rsi, %r11
    sub     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_left:

    # subtract right (i<nx-1)
    mov     -8(%rbp), %rdi
    dec     %rdi
    cmp     %rax, %rdi
    jle     .skip_right
    mov     -24(%rbp), %rdi
    imul    -16(%rbp), %rdi
    mov     %rsi, %r11
    add     %rdi, %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_right:

    # subtract down (j>0)
    test    %rcx, %rcx
    jle     .skip_down
    mov     %rsi, %r11
    sub     -24(%rbp), %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_down:

    # subtract up (j<ny-1)
    mov     -16(%rbp), %rdi
    dec     %rdi
    cmp     %rcx, %rdi
    jle     .skip_up
    mov     %rsi, %r11
    add     -24(%rbp), %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_up:

    # subtract back (k>0)
    test    %rdx, %rdx
    jle     .skip_back
    mov     %rsi, %r11
    dec     %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_back:

    # subtract front (k<nz-1)
    mov     -24(%rbp), %rdi
    dec     %rdi
    cmp     %rdx, %rdi
    jle     .skip_front
    mov     %rsi, %r11
    inc     %r11
    movsd   (%r15,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_front:

    # store q[idx]
    movsd   %xmm2, (%r9,%rsi,8)

    inc     %rdx
    mov     -24(%rbp), %rdi
    cmp     %rdx, %rdi
    jg      .Lk
    inc     %rcx
    mov     -16(%rbp), %rdi
    cmp     %rcx, %rdi
    jg      .Lj
    inc     %rax
    mov     -8(%rbp), %rdi
    cmp     %rax, %rdi
    jg      .Li

    # --- r = b - q, rr = r.r ---
    pxor    %xmm7, %xmm7
    mov     -64(%rbp), %rcx
    xor     %eax, %eax
.Lr_init:
    mov     -40(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lr_init

    # --- p = r ---
    xor     %eax, %eax
.Lp_init:
    movsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lp_init

    # --- main iteration ---
    mov     -32(%rbp), %rcx
    test    %rcx, %rcx
    jle     .Ldone

.Liter:
    # save iteration count
    mov     %rcx, %r14

    # --- q = A(p) ---
    xor     %eax, %eax
.Li2:
    xor     %ecx, %ecx
.Lj2:
    xor     %edx, %edx
.Lk2:
    mov     %rax, %rsi
    imul    -16(%rbp), %rsi
    add     %rcx, %rsi
    imul    -24(%rbp), %rsi
    add     %rdx, %rsi

    movsd   (%r8,%rsi,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm2

    test    %rax, %rax
    jle     .skip_left2
    mov     -24(%rbp), %rdi
    imul    -16(%rbp), %rdi
    mov     %rsi, %r11
    sub     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_left2:

    mov     -8(%rbp), %rdi
    dec     %rdi
    cmp     %rax, %rdi
    jle     .skip_right2
    mov     -24(%rbp), %rdi
    imul    -16(%rbp), %rdi
    mov     %rsi, %r11
    add     %rdi, %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_right2:

    test    %rcx, %rcx
    jle     .skip_down2
    mov     %rsi, %r11
    sub     -24(%rbp), %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_down2:

    mov     -16(%rbp), %rdi
    dec     %rdi
    cmp     %rcx, %rdi
    jle     .skip_up2
    mov     %rsi, %r11
    add     -24(%rbp), %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_up2:

    test    %rdx, %rdx
    jle     .skip_back2
    mov     %rsi, %r11
    dec     %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_back2:

    mov     -24(%rbp), %rdi
    dec     %rdi
    cmp     %rdx, %rdi
    jle     .skip_front2
    mov     %rsi, %r11
    inc     %r11
    movsd   (%r8,%r11,8), %xmm0
    subsd   %xmm0, %xmm2
.skip_front2:

    movsd   %xmm2, (%r9,%rsi,8)

    inc     %rdx
    mov     -24(%rbp), %rdi
    cmp     %rdx, %rdi
    jg      .Lk2
    inc     %rcx
    mov     -16(%rbp), %rdi
    cmp     %rcx, %rdi
    jg      .Lj2
    inc     %rax
    mov     -8(%rbp), %rdi
    cmp     %rax, %rdi
    jg      .Li2

    # --- p.q ---
    pxor    %xmm6, %xmm6
    mov     -64(%rbp), %rcx
    xor     %eax, %eax
.Ldot:
    movsd   (%r8,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6
    inc     %rax
    cmp     %rcx, %rax
    jl      .Ldot

    # alpha = rr / (p.q)
    movsd   %xmm7, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, %xmm5

    # x += alpha*p
    xor     %eax, %eax
.Lx:
    mov     -48(%rbp), %rdi
    movsd   (%rdi,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lx

    # r -= alpha*q
    xor     %eax, %eax
.Lr:
    movsd   (%r10,%rax,8), %xmm1
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lr

    # rr_new = r.r
    pxor    %xmm4, %xmm4
    xor     %eax, %eax
.Lrr:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm4
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lrr

    # beta = rr_new / rr
    movsd   %xmm4, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, %xmm6

    # p = r + beta*p
    xor     %eax, %eax
.Lp:
    movsd   (%r10,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lp

    # rr = rr_new
    movsd   %xmm4, %xmm7

    dec     %r14
    mov     %r14, %rcx
    jnz     .Liter

.Ldone:
    # return rr in xmm0
    movsd   %xmm7, %xmm0

    # restore stack and callee-saved registers
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size cg, .-cg
