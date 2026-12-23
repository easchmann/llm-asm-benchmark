/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * tsteps steps of the explicit 3-D heat stencil on interior points
 * 1 <= i,j,k <= n-2.  Each half-step computes
 *     dst = 0.125*sum6 + 0.25*c     (== c + 0.125*(sum6 - 6c))
 * where sum6 = sum of the six face neighbors and c = center value.
 * Per timestep: A -> B, then B -> A (array bases swapped with xchg).
 * Boundary elements of both arrays are never written.
 *
 * GNU as, AT&T syntax, System V AMD64. Uses AVX + FMA3 (no AVX-512).
 */

    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    /* save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $40, %rsp                  /* 3 stack slots + keeps %rsp 16-aligned */

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov  %rdx, %r12                 /* r12 = src base (first half-step: A) */
    mov  %rcx, %r13                 /* r13 = dst base (first half-step: B) */
    lea  (%rdi,%rdi), %r11          /* r11 = 2*tsteps half-step counter    */
    test %rdi, %rdi
    jle  .Ldone                     /* defensive: tsteps <= 0 -> return    */

    /* --- one-time setup ----------------------------------------------- */
    /* sj = 8*n (byte stride along j), si = 8*n*n (byte stride along i)   */
    mov  %rsi, %rax
    shl  $3, %rax                   /* rax = 8*n                          */
    mov  %rax, %rbp                 /* rbp = sj                           */
    imul %rsi, %rax                 /* rax = 8*n*n                        */
    mov  %rax, %rbx                 /* rbx = si (k stride is fixed 8)     */

    /* m = n-2 interior points per i and j line                           */
    lea  -2(%rsi), %rax
    mov  %rax, (%rsp)               /* [rsp]    = m                       */
    mov  %rax, %r10
    shr  $2, %r10                   /* nv = m >> 2                        */
    shl  $5, %r10                   /* vecbytes = 32*nv                   */
    mov  %r10, 8(%rsp)              /* [rsp+8]  = vecbytes                */
    and  $3, %rax                   /* rem = m & 3                        */
    mov  %rax, 16(%rsp)             /* [rsp+16] = rem                     */

    /* --- half-step loop (full timestep = 2 half-steps) ------------------ */
.Lpass:
    vmovapd .Lc125(%rip), %ymm0     /* ymm0 = 0.125 broadcast             */
    vmovapd .Lc25(%rip),  %ymm1     /* ymm1 = 0.25 broadcast              */

    /* i-base pointers: element (1,1,0) of each array: base + si + sj      */
    lea  (%r12,%rbx), %r14
    add  %rbp, %r14                 /* r14 = isrc                         */
    lea  (%r13,%rbx), %r15
    add  %rbp, %r15                 /* r15 = idst                         */

    mov  (%rsp), %r8                /* i loop counter = m                 */
.Li_test:
    dec  %r8
    js   .Lendpass                  /* done with all i rows               */
.Li_body:
    /* per i row: start at j = 1 (row pointers = i-base)                   */
    mov  (%rsp), %r10               /* j loop counter = m                 */
    mov  %r14, %rcx                 /* rcx = rsrc (row of src, j = 1)     */
    mov  %r15, %rdx                 /* rdx = rdst (row of dst, j = 1)     */
.Lj_test:
    dec  %r10
    js   .Li_adv                    /* done with all j rows               */
.Lj_body:
    /* running pointers into this k row; rax = vsrc, rsi = vdst            */
    lea  8(%rcx), %rax              /* vsrc = rsrc + 8 (element k = 1)    */
    lea  8(%rdx), %rsi              /* vdst = rdst + 8                    */
    lea  8(%rcx), %r9
    add  8(%rsp), %r9               /* r9 == vsrc_end                     */

    /* --- vector loop: 4 doubles at a time ------------------------------ */
.Lvec_loop:
    cmp  %r9, %rax
    jae  .Ltail_setup
    /* center and k neighbors (overlapping unaligned loads)                */
    vmovupd      (%rax),      %ymm2     /* center   = A[i,j,k..k+3]       */
    vmovupd    -8(%rax),      %ymm3     /* k-left   = A[i,j,k-1..k+2]     */
    vmovupd    8(%rax),       %ymm4     /* k-right  = A[i,j,k+1..k+4]     */
    /* i neighbors: [vsrc+si] via base+index, [vsrc-si] via scratch rdi    */
    vmovupd    (%rax,%rbx),   %ymm6     /* i-right                        */
    mov  %rax, %rdi
    sub  %rbx, %rdi
    vmovupd    (%rdi),        %ymm5     /* i-left                         */
    /* j neighbors                                                         */
    vmovupd    (%rax,%rbp),   %ymm8     /* j-right                        */
    mov  %rax, %rdi
    sub  %rbp, %rdi
    vmovupd    (%rdi),        %ymm7     /* j-left                         */

    vaddpd %ymm4, %ymm3, %ymm3      /* sum of k pair                      */
    vaddpd %ymm6, %ymm5, %ymm5      /* sum of i pair                      */
    vaddpd %ymm8, %ymm7, %ymm7      /* sum of j pair                      */
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3      /* ymm3 = sum6                        */
    vmulpd %ymm0, %ymm3, %ymm3      /* 0.125 * sum6                       */
    vfmadd231pd %ymm1, %ymm2, %ymm3 /* += center * 0.25                   */
    vmovupd %ymm3, (%rsi)           /* store result (unaligned)           */

    add  $32, %rax
    add  $32, %rsi
    jmp  .Lvec_loop

    /* --- scalar tail: rem elements (rem < 4) ---------------------------- */
.Ltail_setup:
    mov  16(%rsp), %r9              /* tail element count = rem           */
    test %r9, %r9
    jz   .Lrow_end
.Ltloop:
    vmovsd      (%rax),      %xmm2
    vmovsd    -8(%rax),      %xmm3     /* k-left                         */
    vmovsd    8(%rax),       %xmm4     /* k-right                        */
    vmovsd    (%rax,%rbx),   %xmm6     /* i-right                        */
    mov  %rax, %rdi
    sub  %rbx, %rdi
    vmovsd    (%rdi),        %xmm5     /* i-left                         */
    vmovsd    (%rax,%rbp),   %xmm8     /* j-right                        */
    mov  %rax, %rdi
    sub  %rbp, %rdi
    vmovsd    (%rdi),        %xmm7     /* j-left                         */

    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm7, %xmm3, %xmm3      /* sum6                               */
    vmulsd %xmm0, %xmm3, %xmm3      /* 0.125 * sum6                       */
    vfmadd231sd %xmm1, %xmm2, %xmm3 /* += center * 0.25                   */
    vmovsd %xmm3, (%rsi)

    add  $8, %rax
    add  $8, %rsi
    dec  %r9
    jnz  .Ltloop

.Lrow_end:
    /* advance row pointers to next j row (both arrays)                    */
    add  %rbp, %rcx
    add  %rbp, %rdx
    jmp  .Lj_test

.Li_adv:
    /* advance i-base pointers to next i plane (both arrays)               */
    add  %rbx, %r14
    add  %rbx, %r15
    jmp  .Li_test

.Lendpass:
    /* swap src and dst array bases; after two half-steps per timestep     */
    /* each array is hit once, and the bases restore every 2 half-steps.   */
    xchg %r12, %r13
    dec  %r11
    jnz  .Lpass

.Ldone:
    vzeroupper
    add  $40, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    /* .size must come before the .rodata section switch, otherwise       */
    /* (. - heat3d) spans two sections and is not a constant.             */
    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Lc125:     .double 0.125, 0.125, 0.125, 0.125
.Lc25:      .double 0.25, 0.25, 0.25, 0.25
