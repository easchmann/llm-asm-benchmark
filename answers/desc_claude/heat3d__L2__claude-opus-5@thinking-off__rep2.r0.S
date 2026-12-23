    .section .rodata
    .align 8
.Leighth:
    .quad   0x3FC0000000000000      /* 0.125 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* ---------------------------------------------------------------
   Register allocation inside ONESTEP:
     r8  = n
     r9  = n*n*8      (+i stride, bytes)
     rdi = -(n*n*8)   (-i stride)
     r11 = n*8        (+j stride, bytes)
     rdx = -(n*8)     (-j stride)
     ymm6 = {0.125,...}
     rbx = A, r12 = B           (preserved)
     r15 = src pointer at (i,j,1)
     r10 = dst pointer at (i,j,1)
     r13 = i counter, r14 = j counter
     rax = src cursor, rcx = dst cursor, rsi = k counter
   --------------------------------------------------------------- */

    .macro  ONESTEP src, dst
    lea     8(%r9,%r11), %rax        /* n*n*8 + n*8 + 8 */
    lea     (\src,%rax), %r15
    lea     (\dst,%rax), %r10

    mov     %r8, %r13
    sub     $2, %r13                 /* i iterations = n-2 */
.Listep\@:
    mov     %r8, %r14
    sub     $2, %r14                 /* j iterations = n-2 */
.Ljstep\@:
    mov     %r15, %rax
    mov     %r10, %rcx
    mov     %r8, %rsi
    sub     $2, %rsi                 /* k iterations = n-2 */

    cmp     $4, %rsi
    jl      .Lktail\@
.Lkvec\@:
    vmovupd (%rax), %ymm0                   /* c            */
    vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c          */
    vmovupd (%rax,%r9), %ymm2               /* A[i+1]       */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%rdi), %ymm2, %ymm2       /* Di           */
    vmovupd (%rax,%r11), %ymm3              /* A[j+1]       */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rax,%rdx), %ymm3, %ymm3       /* Dj           */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 8(%rax), %ymm4                  /* A[k+1]       */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4          /* Dk           */
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2             /* *0.125       */
    vaddpd  %ymm0, %ymm2, %ymm2             /* + c          */
    vmovupd %ymm2, (%rcx)
    add     $32, %rax
    add     $32, %rcx
    sub     $4, %rsi
    cmp     $4, %rsi
    jge     .Lkvec\@
.Lktail\@:
    test    %rsi, %rsi
    jle     .Lkdone\@
.Lkscal\@:
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rax,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%rdi), %xmm2, %xmm2
    vmovsd  (%rax,%r11), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rax,%rdx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    add     $8, %rax
    add     $8, %rcx
    dec     %rsi
    jnz     .Lkscal\@
.Lkdone\@:
    add     %r11, %r15
    add     %r11, %r10
    dec     %r14
    jnz     .Ljstep\@

    lea     (%r15,%r11,2), %r15      /* (i,n-1) -> (i+1,1) */
    lea     (%r10,%r11,2), %r10
    dec     %r13
    jnz     .Listep\@
    .endm

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    cmp     $3, %rsi
    jl      .Lret
    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, -48(%rbp)          /* remaining time steps */
    mov     %rsi, %r8                /* n */
    mov     %rdx, %rbx               /* A */
    mov     %rcx, %r12               /* B */

    mov     %r8, %r11
    shl     $3, %r11                 /* n*8 */
    mov     %r8, %r9
    imul    %r8, %r9
    shl     $3, %r9                  /* n*n*8 */
    mov     %r9, %rdi
    neg     %rdi
    mov     %r11, %rdx
    neg     %rdx

    vbroadcastsd .Leighth(%rip), %ymm6

.Ltloop:
    ONESTEP %rbx, %r12               /* B = f(A) */
    ONESTEP %r12, %rbx               /* A = f(B) */
    decq    -48(%rbp)
    jnz     .Ltloop

    vzeroupper
.Lret:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   heat3d, .-heat3d
