    .text

/* ---------------------------------------------------------------
   Macro: one full 3-D Jacobi sweep  dst = stencil(src)

     %r8  = src base pointer
     %r9  = dst base pointer
     %r14 = n
     %rbx = jstride = n*8
     %r11 = istride = n*n*8
     %r10 = n-1  (loop bound)
     ymm14 = 0.125 , ymm15 = 0.25

   Clobbers: rax, rcx, rdx, rsi, rdi, r12, r13, r15, xmm0-5, ymm0-13
   --------------------------------------------------------------- */
    .macro SWEEP id

    mov     $1, %r12                 # i = 1
.Li_loop\id:
    cmp     %r10, %r12
    jge     .Li_done\id

    # row base offsets for plane i
    mov     %r12, %rax
    imul    %r11, %rax               # i * istride
    lea     (%r8,%rax), %rsi         # src + i*istride
    lea     (%r9,%rax), %rdi         # dst + i*istride

    mov     $1, %r13                 # j = 1
.Lj_loop\id:
    cmp     %r10, %r13
    jge     .Lj_done\id

    mov     %r13, %rax
    imul    %rbx, %rax               # j * jstride
    lea     (%rsi,%rax), %rcx        # C  = &src[i][j][0]
    lea     (%rdi,%rax), %rdx        # D  = &dst[i][j][0]

    # k = 1 .. n-2
    mov     $1, %rax                 # k

    mov     %r10, %r15
    sub     $4, %r15                 # vector limit: k <= n-5  => k+3 <= n-2

.Lk_vec\id:
    cmp     %r15, %rax
    jg      .Lk_scalar\id

    lea     (%rcx,%rax,8), %r14      # p = &src[i][j][k]

    vmovupd (%r14), %ymm0            # center
    vmovupd -8(%r14), %ymm1          # k-1
    vmovupd 8(%r14), %ymm2           # k+1
    vaddpd  %ymm2, %ymm1, %ymm1

    mov     %r14, %rax
    sub     %r11, %rax
    vmovupd (%rax), %ymm2            # i-1
    mov     %r14, %rax
    add     %r11, %rax
    vmovupd (%rax), %ymm3            # i+1
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    mov     %r14, %rax
    sub     %rbx, %rax
    vmovupd (%rax), %ymm2            # j-1
    mov     %r14, %rax
    add     %rbx, %rax
    vmovupd (%rax), %ymm3            # j+1
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm1, %ymm1     # 0.125 * sum6
    vmulpd  %ymm15, %ymm0, %ymm0     # 0.25  * center
    vaddpd  %ymm0, %ymm1, %ymm1

    # recover k (it was clobbered in %rax)
    mov     %r14, %rax
    sub     %rcx, %rax
    shr     $3, %rax                 # rax = k

    vmovupd %ymm1, (%rdx,%rax,8)

    add     $4, %rax
    jmp     .Lk_vec\id

.Lk_scalar\id:
    cmp     %r10, %rax
    jge     .Lk_done\id

    lea     (%rcx,%rax,8), %r14

    vmovsd  (%r14), %xmm0            # center
    vmovsd  -8(%r14), %xmm1
    vaddsd  8(%r14), %xmm1, %xmm1

    mov     %r14, %r15
    sub     %r11, %r15
    vaddsd  (%r15), %xmm1, %xmm1
    mov     %r14, %r15
    add     %r11, %r15
    vaddsd  (%r15), %xmm1, %xmm1

    mov     %r14, %r15
    sub     %rbx, %r15
    vaddsd  (%r15), %xmm1, %xmm1
    mov     %r14, %r15
    add     %rbx, %r15
    vaddsd  (%r15), %xmm1, %xmm1

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rdx,%rax,8)

    inc     %rax
    jmp     .Lk_scalar\id

.Lk_done\id:
    inc     %r13
    jmp     .Lj_loop\id

.Lj_done\id:
    inc     %r12
    jmp     .Li_loop\id

.Li_done\id:
    .endm


/* ---------------------------------------------------------------
   void heat3d(long tsteps, long n, double *A, double *B)
       rdi = tsteps, rsi = n, rdx = A, rcx = B
   --------------------------------------------------------------- */
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    test    %rdi, %rdi
    jle     .Lexit
    cmp     $3, %rsi
    jl      .Lexit

    mov     %rdi, -8(%rbp)           # tsteps counter  (saved slot)
    mov     %rdx, -16(%rbp)          # A
    mov     %rcx, -24(%rbp)          # B
    mov     %rsi, -32(%rbp)          # n

    # strides
    mov     %rsi, %rbx
    shl     $3, %rbx                 # jstride = n*8
    mov     %rsi, %r11
    imul    %rsi, %r11
    shl     $3, %r11                 # istride = n*n*8
    mov     %r11, -40(%rbp)

    lea     -1(%rsi), %r10           # n-1
    mov     %r10, -48(%rbp)

    vbroadcastsd .Lk125(%rip), %ymm14
    vbroadcastsd .Lk25(%rip),  %ymm15

.Ltstep:
    # ---- sweep 1 : B = f(A) ----
    mov     -16(%rbp), %r8           # src = A
    mov     -24(%rbp), %r9           # dst = B
    mov     -40(%rbp), %r11
    mov     -48(%rbp), %r10
    SWEEP 1

    # ---- sweep 2 : A = f(B) ----
    mov     -24(%rbp), %r8           # src = B
    mov     -16(%rbp), %r9           # dst = A
    mov     -40(%rbp), %r11
    mov     -48(%rbp), %r10
    SWEEP 2

    decq    -8(%rbp)
    jnz     .Ltstep

.Lexit:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lk125:
    .double 0.125
.Lk25:
    .double 0.25
