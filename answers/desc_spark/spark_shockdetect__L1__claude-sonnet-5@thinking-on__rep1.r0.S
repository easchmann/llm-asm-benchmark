/* x86-64 AT&T assembly implementation of spark_shockdetect
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

    .section .rodata
    .align 16
.Lhalf:
    .quad 0x3FE0000000000000      /* 0.5 */
    .quad 0x3FE0000000000000
    .align 16
.Lpt1:
    .quad 0x3FB999999999999A      /* 0.1 */
    .quad 0x3FB999999999999A
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000
    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x0000000000000000

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rsp, %r11          /* remember rsp so we can restore it later */

    mov     %rdi, %r12          /* n */
    mov     %rsi, %r13          /* q */
    mov     %rdx, %r14          /* shock */
    movapd  %xmm0, %xmm7        /* tiny kept in xmm7 across both loops */

    /* allocate (n+2) doubles on the stack for the sound-speed array */
    lea     2(%r12), %rax
    shl     $3, %rax
    sub     %rax, %rsp
    mov     %rsp, %r15          /* r15 = cbuf, cbuf[m] holds c for j = m-1 */

    /* ---- first loop: compute c[m] = sqrt(gamma*p/max(rho,tiny))
     *      for m = 0 .. n+1  (cells j = -1 .. n)                 ---- */
    xor     %rcx, %rcx
    lea     2(%r12), %rbp       /* loop count = n+2 */
.Lcloop:
    cmp     %rbp, %rcx
    jge     .Lcdone

    mov     %rcx, %rax
    imul    $56, %rax, %rax     /* byte offset of cell m in q */

    movsd   (%r13,%rax), %xmm0        /* rho */
    movsd   32(%r13,%rax), %xmm1      /* p   */
    movsd   40(%r13,%rax), %xmm2      /* gamma */

    maxsd   %xmm7, %xmm0              /* xmm0 = max(rho, tiny) */
    divsd   %xmm0, %xmm1              /* xmm1 = p / max(rho,tiny) */
    mulsd   %xmm2, %xmm1              /* xmm1 = gamma * p / max(rho,tiny) */
    sqrtsd  %xmm1, %xmm1

    movsd   %xmm1, (%r15,%rcx,8)

    inc     %rcx
    jmp     .Lcloop
.Lcdone:

    /* ---- second loop: for i = 0 .. n-1 compute shock[i] ---- */
    xor     %rcx, %rcx
.Lsloop:
    cmp     %r12, %rcx
    jge     .Lsdone

    mov     %rcx, %rax
    imul    $56, %rax, %r8      /* offset of cell m=i   (j = i-1) */
    lea     56(%r8), %r9        /* offset of cell m=i+1 (j = i)   */
    lea     112(%r8), %r10      /* offset of cell m=i+2 (j = i+1) */

    movsd   32(%r13,%r8), %xmm0    /* p[i-1] */
    movsd   32(%r13,%r9), %xmm1    /* p[i]   */
    movsd   32(%r13,%r10), %xmm2   /* p[i+1] */

    movapd  %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3            /* xmm3 = pmin */

    movsd   (%r15,%rcx,8), %xmm4     /* c[i-1] */
    movsd   8(%r15,%rcx,8), %xmm5    /* c[i]   */
    movsd   16(%r15,%rcx,8), %xmm6   /* c[i+1] */

    movapd  %xmm4, %xmm9
    minsd   %xmm5, %xmm9
    minsd   %xmm6, %xmm9            /* xmm9 = cmin */

    movsd   8(%r13,%r10), %xmm10    /* u[i+1] */
    movsd   8(%r13,%r8), %xmm11     /* u[i-1] */
    subsd   %xmm11, %xmm10          /* xmm10 = u[i+1]-u[i-1] */
    mulsd   .Lhalf(%rip), %xmm10    /* xmm10 = div */

    subsd   %xmm0, %xmm2            /* xmm2 = p[i+1]-p[i-1] */
    mulsd   .Lhalf(%rip), %xmm2
    andpd   .Labsmask(%rip), %xmm2  /* xmm2 = grad */

    mulsd   .Lhalf(%rip), %xmm3     /* xmm3 = 0.5*pmin */

    mulsd   .Lpt1(%rip), %xmm9      /* xmm9 = 0.1*cmin */
    xorpd   .Lsignmask(%rip), %xmm9 /* xmm9 = -(0.1*cmin) */

    xor     %eax, %eax
    comisd  %xmm3, %xmm2            /* grad >= 0.5*pmin ? */
    setae   %al

    xor     %edx, %edx
    comisd  %xmm10, %xmm9           /* -(0.1*cmin) >= div ? */
    setae   %dl

    and     %dl, %al
    movzbq  %al, %rax
    mov     %rax, (%r14,%rcx,8)

    inc     %rcx
    jmp     .Lsloop
.Lsdone:

    mov     %r11, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size spark_shockdetect, .-spark_shockdetect
