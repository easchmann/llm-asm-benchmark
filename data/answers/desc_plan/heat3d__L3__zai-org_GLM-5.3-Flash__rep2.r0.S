/* heat3d(long tsteps, long n, double *A, double *B)
   7-point stencil Jacobi sweep, two directional passes per time step.
   GNU as, AT&T syntax, System V x86-64.  Uses AVX (256-bit) for the
   main loop and scalar double arithmetic for the tail elements.

   Formula per interior point (i,j,k), 1 <= i,j,k <= n-2:
     B = A + 0.125 * (A[i-1]+A[i+1]+A[j-1]+A[j+1]+A[k-1]+A[k+1] - 6*A)
   with the adds evaluated left to right; boundary elements unchanged. */

    .text
    .p2align 4
    .globl heat3d
    .type   heat3d, @function

/* One directional pass: dst := stencil(src).
   r14 = src base pointer, r15 = dst base pointer (fixed inside macro).
   Clobbers: rax, rdi, rsi, rdx, rcx, r8-r11, ymm0-ymm8.
   Preserves: rbx, rbp, r12, r13, r14, r15, ymm14 (0.125), ymm15 (6.0). */
.macro PASS
    /* rsi = m = n-2 : plane counter (i runs over interior planes 1..m) */
    lea     -2(%rbp), %rsi
.Lplane\@:
    /* rcx = byte offset of plane i, where i = (n-1) - rsi */
    lea     -1(%rbp), %rcx
    sub     %rsi, %rcx
    imul    %r13, %rcx                  /* i * 8*n*n */
    /* Six row pointers, all starting at element index 1 of their row:
       r8  : src (i,   j, k)   center row
       r9  : src (i,   j-1, k)
       r10 : src (i,   j+1, k)
       r11 : src (i-1, j, k)
       rax : src (i+1, j, k)
       rdi : dst (i,   j, k)                                 */
    lea     (%r14,%rcx), %r8
    add     %r12, %r8
    add     $8, %r8
    mov     %r8, %r9
    sub     %r12, %r9
    lea     (%r8,%r12), %r10
    mov     %r8, %r11
    sub     %r13, %r11
    lea     (%r8,%r13), %rax
    lea     (%r15,%rcx), %rdi
    add     %r12, %rdi
    add     $8, %rdi
    /* rdx = m : row counter (j runs over interior rows 1..m) */
    lea     -2(%rbp), %rdx
.Lrow\@:
    .p2align 4
    /* q = m / 4 full AVX blocks per row */
    lea     -2(%rbp), %rcx
    shr     $2, %rcx
    je      .Ltail\@
.Lblk\@:
    vmovupd -8(%r8), %ymm0              /* center row: A[k-1..k+2] */
    vmovupd (%r8), %ymm1                /* center row: A[k..k+3]   */
    vmovupd 8(%r8), %ymm2               /* center row: A[k+1..k+4] */
    vmovupd (%r9), %ymm3                /* row j-1    : A[k..k+3]  */
    vmovupd (%r10), %ymm4               /* row j+1    : A[k..k+3]  */
    vmovupd (%r11), %ymm5               /* plane i-1  : A[k..k+3]  */
    vmovupd (%rax), %ymm6               /* plane i+1  : A[k..k+3]  */
    vaddpd  %ymm6, %ymm5, %ymm7         /* s  = A[i-1] + A[i+1]        */
    vaddpd  %ymm3, %ymm7, %ymm7         /* s += A[j-1]                 */
    vaddpd  %ymm4, %ymm7, %ymm7         /* s += A[j+1]                 */
    vaddpd  %ymm0, %ymm7, %ymm7         /* s += A[k-1]                 */
    vaddpd  %ymm2, %ymm7, %ymm7         /* s += A[k+1]                 */
    vmulpd  %ymm15, %ymm1, %ymm8        /* t  = center * 6.0           */
    vsubpd  %ymm8, %ymm7, %ymm7         /* s -= t                      */
    vmulpd  %ymm14, %ymm7, %ymm7        /* s *= 0.125                  */
    vaddpd  %ymm1, %ymm7, %ymm7         /* s += center                 */
    vmovupd %ymm7, (%rdi)
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rax
    addq    $32, %rdi
    dec     %rcx
    jnz     .Lblk\@
.Ltail\@:
    /* r = m & 3 scalar elements */
    lea     -2(%rbp), %rcx
    and     $3, %rcx
    je      .Lrowadv\@
.Lscl\@:
    vmovsd  (%r8), %xmm0                /* center       */
    vmovsd  -8(%r8), %xmm1              /* A[k-1]       */
    vmovsd  8(%r8), %xmm2               /* A[k+1]       */
    vmovsd  (%r9), %xmm3                /* A[j-1]       */
    vmovsd  (%r10), %xmm4               /* A[j+1]       */
    vmovsd  (%r11), %xmm5               /* A[i-1]       */
    vmovsd  (%rax), %xmm6               /* A[i+1]       */
    vaddsd  %xmm6, %xmm5, %xmm5         /* s  = A[i-1] + A[i+1]        */
    vaddsd  %xmm3, %xmm5, %xmm5         /* s += A[j-1]                 */
    vaddsd  %xmm4, %xmm5, %xmm5         /* s += A[j+1]                 */
    vaddsd  %xmm1, %xmm5, %xmm5         /* s += A[k-1]                 */
    vaddsd  %xmm2, %xmm5, %xmm5         /* s += A[k+1]                 */
    vmulsd  %xmm15, %xmm0, %xmm7        /* t  = center * 6.0           */
    vsubsd  %xmm7, %xmm5, %xmm5         /* s -= t                      */
    vmulsd  %xmm14, %xmm5, %xmm5        /* s *= 0.125                  */
    vaddsd  %xmm0, %xmm5, %xmm5         /* s += center                 */
    vmovsd  %xmm5, (%rdi)
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rax
    addq    $8, %rdi
    dec     %rcx
    jnz     .Lscl\@
.Lrowadv\@:
    /* Pointers are at (row j, element n-1); add 16 bytes = move forward
       2 elements, which lands exactly at (row j+1, element 1). */
    addq    $16, %r8
    addq    $16, %r9
    addq    $16, %r10
    addq    $16, %r11
    addq    $16, %rax
    addq    $16, %rdi
    dec     %rdx
    jnz     .Lrow\@
    dec     %rsi
    jnz     .Lplane\@
.endm

heat3d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    mov     %rdx, (%rsp)                /* saved A */
    mov     %rcx, 8(%rsp)               /* saved B */
    mov     %rsi, %rbp                  /* rbp = n */
    mov     %rdi, %rbx                  /* rbx = tsteps */

    mov     %rbp, %r12
    shl     $3, %r12                    /* r12 = row stride    = 8*n      */
    mov     %rbp, %r13
    imul    %r12, %r13                  /* r13 = plane stride  = 8*n*n    */

    vmovapd .Lc125(%rip), %ymm14        /* 0.125 broadcast */
    vmovapd .Lc6(%rip),   %ymm15        /* 6.0   broadcast */

    .p2align 4
.Lstep:
    mov     (%rsp), %r14                /* r14 = A (source) */
    mov     8(%rsp), %r15               /* r15 = B (dest)   */
    PASS                                /* A -> B */
    xchg    %r14, %r15                  /* r14 = B, r15 = A */
    PASS                                /* B -> A */
    dec     %rbx
    jnz     .Lstep

    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 5
.Lc125:
    .double 0.125, 0.125, 0.125, 0.125
    .p2align 5
.Lc6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
