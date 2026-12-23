/* x86-64 AT&T syntax, SysV ABI
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    mov     %rdi, %r8          /* r8 = tsteps counter */
    test    %r8, %r8
    jle     .Ldone

    lea     -2(%rsi), %r9      /* r9 = count = n - 2 */
    cmp     $0, %r9
    jle     .Ldone

    vbroadcastsd .Lthird(%rip), %ymm0   /* ymm0 = {1/3, 1/3, 1/3, 1/3} */

.Ltstep_loop:
    /* ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ---- */
    lea     8(%rdx), %r10      /* r10 -> A[1] */
    lea     8(%rcx), %r11      /* r11 -> B[1] */
    mov     %r9, %rax          /* rax = remaining count */

.Lpass1_vec:
    cmp     $4, %rax
    jl      .Lpass1_scalar
    vmovupd -8(%r10), %ymm1    /* A[i-1 .. i+2] */
    vmovupd  (%r10), %ymm2     /* A[i   .. i+3] */
    vmovupd  8(%r10), %ymm3    /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    add     $32, %r10
    add     $32, %r11
    sub     $4, %rax
    jmp     .Lpass1_vec

.Lpass1_scalar:
    test    %rax, %rax
    jz      .Lpass1_done
.Lpass1_scalar_loop:
    movsd   -8(%r10), %xmm1
    addsd    (%r10), %xmm1
    addsd    8(%r10), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   %xmm1, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lpass1_scalar_loop
.Lpass1_done:

    /* ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ---- */
    lea     8(%rcx), %r10      /* r10 -> B[1] */
    lea     8(%rdx), %r11      /* r11 -> A[1] */
    mov     %r9, %rax

.Lpass2_vec:
    cmp     $4, %rax
    jl      .Lpass2_scalar
    vmovupd -8(%r10), %ymm1
    vmovupd  (%r10), %ymm2
    vmovupd  8(%r10), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    add     $32, %r10
    add     $32, %r11
    sub     $4, %rax
    jmp     .Lpass2_vec

.Lpass2_scalar:
    test    %rax, %rax
    jz      .Lpass2_done
.Lpass2_scalar_loop:
    movsd   -8(%r10), %xmm1
    addsd    (%r10), %xmm1
    addsd    8(%r10), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   %xmm1, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lpass2_scalar_loop
.Lpass2_done:

    dec     %r8
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.3333333333333333
