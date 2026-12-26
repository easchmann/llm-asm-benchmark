    .text

/* ---------------------------------------------------------------
   Macro: one full 3-D Jacobi sweep  dst = stencil(src)

     %r8  = src base pointer
     %r9  = dst base pointer
     %rbx = jstride = n*8
     %r11 = istride = n*n*8
     %r10 = n-1  (loop bound)
     ymm14 = 0.125 , ymm15 = 0.25

   Clobbers: rax, rcx, rdx, rsi, rdi, r12, r13, r14, r15,
             xmm0-3, ymm0-3
   --------------------------------------------------------------- */
    .macro SWEEP id

    mov     $1, %r12                 # i = 1
.Li_loop\id:
    cmp     %r10, %r12
    jge     .Li_done\id

    # plane base offsets for plane i
    mov     %r12, %rax
    imul    %r11, %rax               # i * istride
    lea     (%r8,%rax), %rsi         # src + i*istride
    lea     (%r9,%rax), %rdi         # dst + i*istride

    mov     $1, %r13                 # j = 1
    # rsi currently points at src[i][0][0]; advance to j=1 rows
    add     %rbx, %rsi               # &src[i][1][0]
    add     %rbx, %rdi               # &dst[i][1][0]

.Lj_loop\id:
    cmp     %r10, %r13
    jge     .Lj_done\id

    lea     8(%rsi), %rcx            # p = &src[i][j][1]
    lea     8(%rdi), %rdx            # q = &dst[i][j][1]

    mov     $1, %rax                 # k = 1

    mov     %r10, %r15
    sub     $4, %r15                 # vector limit: k <= n-5  => k+3 <= n-2
    cmp     %r15, %rax
    jg      .Lk_scalar\id

.Lk_vec\id:
    vmovupd (%rcx), %ymm0            # center
    vmovupd -8(%rcx), %ymm1          # k-1
    vaddpd  8(%rcx), %ymm1, %ymm1    # + k+1

    mov     %rcx, %r14
    sub     %r11, %r14
    vaddpd  (%r14), %ymm1, %ymm1     # i-1
    mov     %rcx, %r14
    add     %r11, %r14
    vaddpd  (%r14), %ymm1, %ymm1     # i+1

    mov     %rcx, %r14
    sub     %rbx, %r14
    vaddpd  (%r14), %ymm1, %ymm1     # j-1
    mov     %rcx, %r14
    add     %rbx, %r14
    vaddpd  (%r14), %ymm1, %ymm1     # j+1

    vmulpd  %ymm14, %ymm1, %ymm1     # 0.125 * sum6
    vmulpd  %ymm15, %ymm0, %ymm0     # 0.25  * center
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    add     $32, %rcx
    add     $32, %rdx
    add     $4, %rax
    cmp     %r15, %rax
    jle     .Lk_vec\id

.Lk_scalar\id:
    cmp     %r10, %rax
    jge     .Lk_done\id

.Lk_sloop\id:
    vmovsd  (%rcx), %xmm0            # center
    vmovsd  -8(%rcx), %xmm1
    vaddsd  8(%rcx), %xmm1, %xmm1

    mov     %rcx, %r14
    sub     %r11, %r14
    vaddsd  (%r14), %xmm1, %xmm1
    mov     %rcx, %r14
    add     %r11, %r14
    vaddsd  (%r14), %xmm1, %xmm1

    mov     %rcx, %r14
    sub     %rbx, %r14
    vaddsd  (%r14), %xmm1, %xmm1
    mov     %rcx, %r14
    add     %rbx, %r14
    vaddsd  (%r14), %xmm1, %xmm1

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rdx)

    add     $8, %rcx
    add     $8, %rdx
    inc     %rax
    cmp     %r10, %rax
    jl      .Lk_sloop\id

.Lk_done\id:
    add     %rbx, %rsi               # next j row
    add     %rbx, %rdi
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
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp                # locals addressed via %rsp (below saves)

    test    %rdi, %rdi
    jle     .Lexit
    cmp     $3, %rsi
    jl      .Lexit

    mov     %rdi, 0(%rsp)            # tsteps counter
    mov     %rdx, 8(%rsp)            # A
    mov     %rcx, 16(%rsp)           # B

    # strides
    mov     %rsi, %rbx
    shl     $3, %rbx                 # jstride = n*8
    mov     %rsi, %r11
    imul    %rsi, %r11
    shl     $3, %r11                 # istride = n*n*8
    mov     %r11, 24(%rsp)

    lea     -1(%rsi), %r10           # n-1
    mov     %r10, 32(%rsp)

    vbroadcastsd .Lk125(%rip), %ymm14
    vbroadcastsd .Lk25(%rip),  %ymm15

.Ltstep:
    # ---- sweep 1 : B = f(A) ----
    mov     8(%rsp), %r8             # src = A
    mov     16(%rsp), %r9            # dst = B
    mov     24(%rsp), %r11
    mov     32(%rsp), %r10
    SWEEP 1

    # ---- sweep 2 : A = f(B) ----
    mov     16(%rsp), %r8            # src = B
    mov     8(%rsp), %r9             # dst = A
    mov     24(%rsp), %r11
    mov     32(%rsp), %r10
    SWEEP 2

    decq    0(%rsp)
    jnz     .Ltstep

.Lexit:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lk125:
    .double 0.125
.Lk25:
    .double 0.25
