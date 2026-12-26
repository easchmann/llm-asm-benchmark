    .text
    .globl  fft
    .type   fft, @function

/* void fft(long n, const double *tw, const double *x, double *y)
     rdi = n, rsi = tw, rdx = x, rcx = y                        */

fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $1, %rdi
    jne     .Lbig

    /* n == 1: plain copy of one complex number */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lbig:
    /* ---------- bit-reversal permutation copy: y[rev(i)] = x[i] ---------- */
    mov     %rdi, %r11
    shl     $4, %r11                /* r11 = nb = 16*n (total bytes)        */
    mov     %rdi, %r10
    shr     $1, %r10                /* r10 = n/2  (top bit mask)            */
    xor     %r9d, %r9d              /* r9  = 16*i                           */
    xor     %r8d, %r8d              /* r8  = j = rev(i)                     */
.Lbr:
    movupd  (%rdx,%r9), %xmm0
    mov     %r8, %rbx
    shl     $4, %rbx
    movupd  %xmm0, (%rcx,%rbx)
    mov     %r10, %rbx              /* m = n/2                              */
.Lbri:
    test    %rbx, %r8
    jz      .Lbrd
    xor     %rbx, %r8
    shr     $1, %rbx
    jmp     .Lbri
.Lbrd:
    or      %rbx, %r8
    add     $16, %r9
    cmp     %r11, %r9
    jb      .Lbr

    mov     %r11, %rdi              /* rdi = nb = 16*n                      */

    /* ---------------- stage h = 1 (all twiddles are 1) -------------------
       Each 32-byte group holds complex a (low lane) and b (high lane).
       Result must be [a+b (low lane), a-b (high lane)].                   */
    xor     %r10d, %r10d
.Ls1:
    vmovupd (%rcx,%r10), %ymm0              /* [a , b]                      */
    vextractf128 $1, %ymm0, %xmm1           /* b                            */
    vaddpd  %xmm1, %xmm0, %xmm2             /* a+b                          */
    vsubpd  %xmm1, %xmm0, %xmm3             /* a-b                          */
    vinsertf128 $1, %xmm3, %ymm2, %ymm0     /* [a+b , a-b]                  */
    vmovupd %ymm0, (%rcx,%r10)
    add     $32, %r10
    cmp     %rdi, %r10
    jb      .Ls1

    /* ------------------- stages h = 2, 4, 8, ... , n/2 ------------------- */
    mov     $32, %r8                /* hb = 16*h, h = 2                     */
    mov     %rdi, %r9
    shr     $2, %r9                 /* sb = 16*stride, stride = n/(2h)=n/4  */

.Lstage:
    cmp     %rdi, %r8
    jae     .Ldone                  /* h >= n  ->  finished                 */
    lea     (%r8,%r8), %r14         /* block step = 2*hb                    */
    xor     %r10d, %r10d            /* pb = block byte offset               */
.Lblock:
    lea     (%rcx,%r10), %r13       /* lower half base                      */
    lea     (%r13,%r8), %r15        /* upper half base                      */
    xor     %r11d, %r11d            /* kb = 16*k                            */
    xor     %r12d, %r12d            /* tb = 16*stride*k                     */
.Lk:
    vmovupd (%r13,%r11), %ymm0              /* u  : 2 complex               */
    vmovupd (%r15,%r11), %ymm1              /* v  : 2 complex               */
    vmovupd (%rsi,%r12), %xmm2              /* w[k]                         */
    lea     (%r12,%r9), %rbx
    vmovupd (%rsi,%rbx), %xmm3              /* w[k+1]                       */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* [w(k) , w(k+1)]              */

    vmovddup %ymm2, %ymm3                   /* [wr,wr | wr',wr']            */
    vunpckhpd %ymm2, %ymm2, %ymm4           /* [wi,wi | wi',wi']            */
    vshufpd $0x05, %ymm1, %ymm1, %ymm5      /* [vi,vr | vi',vr']            */
    vmulpd  %ymm3, %ymm1, %ymm6             /* [vr*wr, vi*wr | ...]         */
    vmulpd  %ymm4, %ymm5, %ymm7             /* [vi*wi, vr*wi | ...]         */
    vaddsubpd %ymm7, %ymm6, %ymm6           /* w*v                          */

    vaddpd  %ymm6, %ymm0, %ymm1             /* u + w*v                      */
    vsubpd  %ymm6, %ymm0, %ymm2             /* u - w*v                      */
    vmovupd %ymm1, (%r13,%r11)
    vmovupd %ymm2, (%r15,%r11)

    add     $32, %r11
    lea     (%r12,%r9,2), %r12
    cmp     %r8, %r11
    jb      .Lk

    add     %r14, %r10
    cmp     %rdi, %r10
    jb      .Lblock

    add     %r8, %r8                /* h *= 2                               */
    shr     $1, %r9                 /* stride /= 2                          */
    jmp     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
