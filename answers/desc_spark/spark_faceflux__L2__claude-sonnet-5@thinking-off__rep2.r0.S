/* spark_faceflux.S
 * x86-64 SysV, AT&T syntax, SSE2/AVX scalar doubles.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* Cell stride in doubles */
#define STRIDE 7

/* Offsets within a cell */
#define O_RHO  0
#define O_U    8
#define O_V    16
#define O_W    24
#define O_P    32
#define O_G    40
#define O_EPS  48

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    sub     $8, %rsp          /* align */

    /* args:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8   = flux
    */
    /* Save scalar args to stack frame (we pushed rdi,rsi,rdx,rcx above at offsets) */
    /* layout from rsp (after sub 8):
       0: pad
       8: rcx (hybrid)
       16: rdx (shock)
       24: rsi (q)
       32: rdi (n)
       40: r15
       48: r14
       56: r13
       64: r12
       72: rbx
       80: rbp
       88: ret addr
    */
    movsd   %xmm0, 96(%rsp)    /* tiny -- will extend frame below actually; recompute layout */

    /* To keep things manageable, allocate a proper local frame instead. */
    add     $8, %rsp
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp

    /* Re-enter with clean frame management */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* local frame:
       [rsp+0]  n
       [rsp+8]  q
       [rsp+16] shock
       [rsp+24] hybrid
       [rsp+32] tiny
       [rsp+40] smalldens
       [rsp+48] smallpres
       [rsp+56] cvisc
       [rsp+64] flux
       [rsp+72] qplus array ptr  (n+2 cells * 7 doubles)
       [rsp+80] qminus array ptr
       [rsp+88] fflat array ptr (n+2 longs as doubles store? use doubles)
       [rsp+96] saved rsp for alloca region
    */
    sub     $112, %rsp

    movq    %rdi, 0(%rsp)      /* n */
    movq    %rsi, 8(%rsp)      /* q */
    movq    %rdx, 16(%rsp)     /* shock */
    movq    %rcx, 24(%rsp)     /* hybrid */
    movsd   %xmm0, 32(%rsp)    /* tiny */
    movsd   %xmm1, 40(%rsp)    /* smalldens */
    movsd   %xmm2, 48(%rsp)    /* smallpres */
    movsd   %xmm3, 56(%rsp)    /* cvisc */
    movq    %r8, 64(%rsp)      /* flux */

    /* Allocate arrays on stack (dynamic size based on n).
       We need, for cells -1..n (that's n+2 cells), qplus[7], qminus[7], fflat (double).
       Total doubles: (n+2)*7*2 + (n+2) = (n+2)*15
    */
    movq    0(%rsp), %rax      /* n */
    addq    $2, %rax           /* n+2 */
    movq    %rax, %r9          /* r9 = n+2 */
    imulq   $15, %rax, %rax    /* total doubles */
    imulq   $8, %rax, %rax     /* bytes */
    addq    $63, %rax
    andq    $-64, %rax         /* align 64 */
    subq    %rax, %rsp
    movq    %rsp, %r10         /* base of scratch region */

    /* layout inside scratch:
       qplus:  r10 + 0,              (n+2)*7 doubles
       qminus: r10 + (n+2)*7*8
       fflat:  r10 + (n+2)*7*8*2
    */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    imulq   $8, %rax, %rax     /* bytes per plane */
    movq    %r10, %rbx
    leaq    (%rbx,%rax), %r11  /* qminus base */
    leaq    (%r11,%rax), %r12  /* fflat base */

    movq    %rbx, 72(%rsp)     /* qplus base */
    movq    %r11, 80(%rsp)     /* qminus base */
    movq    %r12, 88(%rsp)     /* fflat base */
    movq    %r9,  96(%rsp)     /* n+2 */
    movq    %r10, 104(%rsp)    /* scratch base for later free */

    /* ---------- Phase 1: compute flattening f_C for C = -1..n ---------- */
    /* f_C = min(ftil_{C-1}, ftil_C, ftil_{C+1})
       We need ftil_j for j = -2..n+1 (that's C-1..C+1 range covering -1..n).
       Compute ftil on the fly for each C by computing ftil at j=C-1,C,C+1 each time (simple, recompute).
       ftil_j depends on p at j-2..j+2 and gamma_j, p_j, u_{j+1}, u_{j-1}.
    */

    movq    8(%rsp), %r13      /* q base pointer */
    movq    0(%rsp), %r14      /* n */

    /* loop C from -1 to n inclusive */
    movq    $-1, %r15          /* C */
.Lflat_loop:
    cmpq    %r14, %r15
    jg      .Lflat_done

    /* compute ftil for j = C-1, C, C+1 into xmm4,xmm5,xmm6 */
    movq    %r15, %rax
    decq    %rax
    call    .Lftil_compute_wrapper1
    movsd   %xmm0, %xmm4

    movq    %r15, %rax
    call    .Lftil_compute_wrapper2
    movsd   %xmm0, %xmm5

    movq    %r15, %rax
    incq    %rax
    call    .Lftil_compute_wrapper3
    movsd   %xmm0, %xmm6

    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4

    /* store f_C at fflat[C+1] */
    movq    88(%rsp), %r12
    movq    %r15, %rax
    incq    %rax
    imulq   $8, %rax, %rax
    movsd   %xmm4, (%r12,%rax)

    incq    %r15
    jmp     .Lflat_loop

.Lflat_done:
    jmp     .Lphase2_entry

/* ftil computation subroutine wrappers: since we can't easily "call" a local label
   with proper linkage in this flat layout without clobbering, implement ftil inline
   as a macro-like block using a real callable function below. */

.Lftil_compute_wrapper1:
    jmp     .Lftil_compute
.Lftil_compute_wrapper2:
    jmp     .Lftil_compute
.Lftil_compute_wrapper3:
    jmp     .Lftil_compute

/* .Lftil_compute: input rax = j, uses r13=q base, returns ftil in xmm0.
   Clamps indices j-2..j+2 to valid range [-4, n+3] implicitly guaranteed by caller domain.
   Cell index i maps to q offset: (i+4)*7*8 bytes from q base.
*/
.Lftil_compute:
    push    %rax
    push    %rbx
    push    %rcx
    push    %rdx
    /* rax = j */
    movq    %rax, %rbx         /* j */

    /* helper macro to load p at index j+off into xmm reg */
    /* p_{j+1} */
    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm1   /* p_{j+1} */

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm2   /* p_{j-1} */

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    movq    %rbx, %rax
    call    .Lfabs_xmm3            /* |p_{j+1}-p_{j-1}| in xmm3 */
    movsd   %xmm3, %xmm8           /* Delta p_j */

    leaq    2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm4   /* p_{j+2} */

    leaq    -2(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_P(%r13,%rcx), %xmm5   /* p_{j-2} */

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, %xmm3
    call    .Lfabs_xmm3
    movsd   %xmm3, %xmm9            /* |p_{j+2}-p_{j-2}| */

    /* eta = 1e-99 */
    mov     $0x1DC0123887C9FCDE, %rax /* bit pattern not reliable; use safer constant load below */
    /* Instead load eta via memory constant */
    movsd   .Leta(%rip), %xmm10
    maxsd   %xmm10, %xmm9            /* denom = max(eta, |Dp2|) */

    movsd   %xmm8, %xmm0
    divsd   %xmm9, %xmm0             /* b_j */

    /* Z_j = Delta p_j / (gamma_j * p_j) */
    leaq    0(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_G(%r13,%rcx), %xmm11   /* gamma_j */
    movsd   O_P(%r13,%rcx), %xmm12   /* p_j */
    mulsd   %xmm12, %xmm11           /* gamma_j*p_j */
    movsd   %xmm8, %xmm13
    divsd   %xmm11, %xmm13           /* Z_j */

    /* a_j = clamp((0.85-b_j)/0.10, 0,1) */
    movsd   .Lc85(%rip), %xmm14
    subsd   %xmm0, %xmm14            /* 0.85 - b_j */
    movsd   .Linv010(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    /* clamp 0..1 */
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    movsd   .Lone(%rip), %xmm0
    minsd   %xmm0, %xmm14             /* a_j in xmm14 */

    /* second = clamp((0.75-Z_j)/0.5, 0,1) */
    movsd   .Lc75(%rip), %xmm1
    subsd   %xmm13, %xmm1
    movsd   .Linv05(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1              /* in xmm1 */

    movsd   %xmm14, %xmm2
    maxsd   %xmm1, %xmm2              /* f~ candidate = max(a_j, clamped) */

    /* condition: u_{j+1} < u_{j-1} */
    leaq    1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm3   /* u_{j+1} */

    leaq    -1(%rbx), %rcx
    addq    $4, %rcx
    imulq   $56, %rcx, %rcx
    movsd   O_U(%r13,%rcx), %xmm4   /* u_{j-1} */

    comisd  %xmm4, %xmm3            /* compare u_{j+1} vs u_{j-1} */
    jb      .Lftil_use_candidate
    movsd   .Lone(%rip), %xmm0
    jmp     .Lftil_ret
.Lftil_use_candidate:
    movsd   %xmm2, %xmm0
.Lftil_ret:
    pop     %rdx
    pop     %rcx
    pop     %rbx
    pop     %rax
    ret

.Lfabs_xmm3:
    /* abs value of xmm3 in place, using mask */
    andpd   .Labsmask(%rip), %xmm3
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Leta:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lone:
    .double 1.0
.Linv010:
    .double 10.0
.Linv05:
    .double 2.0
.Lthird:
    .double 0.3333333333333333
.Lseventhsixth:
    .double 1.1666666666666667
.Lelevensixth:
    .double 1.8333333333333333
.Lsixthneg:
    .double -0.16666666666666666
.Lfivesixth:
    .double 0.8333333333333334
.Lfourthird:
    .double 1.3333333333333333
.L1312:
    .double 1.0833333333333333
.Lquarter:
    .double 0.25
.Ltau5eps:
    .double 1e-36
.Lgp0:
    .double 0.1
.Lgp1:
    .double 0.6
.Lgp2:
    .double 0.3
.Lgm0:
    .double 0.3
.Lgm1:
    .double 0.6
.Lgm2:
    .double 0.1
.Lhalf:
    .double 0.5
.Lzero:
    .double 0.0
    .text

.Lphase2_entry:

    /* ---------- Phase 2: reconstruction for C = -1..n, all 7 variables ---------- */
    movq    0(%rsp), %r14     /* n */
    movq    8(%rsp), %r13     /* q */
    movq    72(%rsp), %rbx    /* qplus base */
    movq    80(%rsp), %r11    /* qminus base */
    movq    88(%rsp), %r12    /* fflat base */

    movq    $-1, %r15         /* C */
.Lrecon_loop:
    cmpq    %r14, %r15
    jg      .Lrecon_done

    /* load f_C */
    movq    %r15, %rax
    incq    %rax
    imulq   $8, %rax, %rax
    movsd   (%r12,%rax), %xmm15     /* f_C */
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14          /* 1 - f_C */

    xorq    %rdi, %rdi              /* variable index 0..6 */
.Lvar_loop:
    cmpq    $7, %rdi
    jge     .Lvar_done

    /* compute cell offsets for C-2..C+2 */
    /* base cell index = C+4 (since q offset uses i+4) */
    movq    %r15, %rax
    addq    $4, %rax                /* this is index for C */
    /* We need values at C-2,-1,0,+1,+2 relative */
    movq    %rax, %rcx
    subq    $2, %rcx
    imulq   $56, %rcx, %rcx
    movsd   (%r13,%rcx,1,%rdi,8), %xmm0   /* wrong addressing; fix below */

    /* Proper addressing: element addr = q + (cellindex*56) + var*8 */
    movq    %rax, %rcx
    subq    $2, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    movsd   (%rsi,%rdi,8), %xmm0    /* q_{-2} */

    movq    %rax, %rcx
    decq    %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    movsd   (%rsi,%rdi,8), %xmm1    /* q_{-1} */

    movq    %rax, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    movsd   (%rsi,%rdi,8), %xmm2    /* q_0 */

    movq    %rax, %rcx
    incq    %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    movsd   (%rsi,%rdi,8), %xmm3    /* q_1 */

    movq    %rax, %rcx
    addq    $2, %rcx
    imulq   $56, %rcx, %rdx
    leaq    (%r13,%rdx), %rsi
    movsd   (%rsi,%rdi,8), %xmm4    /* q_2 */

    /* xmm0=q-2 xmm1=q-1 xmm2=q0 xmm3=q1 xmm4=q2 */

    /* P1 = 1/3*q-2 - 7/6*q-1 + 11/6*q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lthird(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lseventhsixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lelevensixth(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* P1 in xmm5 */

    /* P2 = -1/6*q-1 + 5/6*q0 + 1/3*q1 */
    movsd   %xmm1, %xmm6
    mulsd   .Lsixthneg(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lfivesixth(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    addsd   %xmm7, %xmm6              /* P2 in xmm6 */

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd   %xmm2, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lfivesixth(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   .Lsixthneg(%rip), %xmm8
    addsd   %xmm8, %xmm7               /* P3 in xmm7 */

    /* M1 = -1/6*q-2 + 5/6*q-1 + 1/3*q0 */
    movsd   %xmm0, %xmm8
    mulsd   .Lsixthneg(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lfivesixth(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    addsd   %xmm9, %xmm8                /* M1 in xmm8 */

    /* M2 = 1/3*q-1 + 5/6*q0 - 1/6*q1 */
    movsd   %xmm1, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lfivesixth(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lsixthneg(%rip), %xmm10
    addsd   %xmm10, %xmm9                /* M2 in xmm9 */

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd   %xmm2, %xmm10
    mulsd   .Lelevensixth(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lseventhsixth(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lthird(%rip), %xmm11
    addsd   %xmm11, %xmm10                /* M3 in xmm10 */

    /* beta1 = 13/12*(q-2 - 2q-1 + q0)^2 + 1/4*(q-2 -4q-1+3q0)^2 */
    movsd   %xmm0, %xmm11
    movsd   %xmm1, %xmm12
    addsd   %xmm12, %xmm12            /* 2*q-1 */
    subsd   %xmm12, %xmm11
    addsd   %xmm2, %xmm11              /* q-2-2q-1+q0 */
    mulsd   %xmm11, %xmm11
    mulsd   .L1312(%rip), %xmm11

    movsd   %xmm1, %xmm12
    mulsd   .Lfourmul(%rip), %xmm12    /* placeholder; define constant 4.0 below */
    movsd   %xmm0, %xmm13
    subsd   %xmm12, %xmm13
    movsd   %xmm2, %xmm12
    mulsd   .Lthreemul(%rip), %xmm12
    addsd   %xmm12, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lquarter(%rip), %xmm13
    addsd   %xmm13, %xmm11               /* beta1 in xmm11 */

    /* beta2 = 13/12*(q-1-2q0+q1)^2 + 1/4*(q-1-q1)^2 */
    movsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .L1312(%rip), %xmm12

    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lquarter(%rip), %xmm13
    addsd   %xmm13, %xmm12               /* beta2 in xmm12 */

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd   %xmm2, %xmm13
    movsd   %xmm3, %xmm14b
    addsd   %xmm14b, %xmm14b
    subsd   %xmm14b, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .L1312(%rip), %xmm13

    movsd   %xmm2, %xmm14b
    mulsd   .Lthreemul(%rip), %xmm14b
    movsd   %xmm3, %xmm14c
    mulsd   .Lfourmul(%rip), %xmm14c
    subsd   %xmm14c, %xmm14b
    addsd   %xmm4, %xmm14b
    mulsd   %xmm14b, %xmm14b
    mulsd   .Lquarter(%rip), %xmm14b
    addsd   %xmm14b, %xmm13               /* beta3 in xmm13 */

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm11, %xmm14d
    subsd   %xmm13, %xmm14d
    andpd   .Labsmask(%rip), %xmm14d      /* tau5 */

    /* alpha+_k = g+_k*(1+tau5/(beta_k+eps)) for k=1,2,3 using beta1,beta2,beta3 */
    movsd   %xmm11, %xmm15b
    addsd   .Ltau5eps(%rip), %xmm15b
    movsd   %xmm14d, %xmm0b
    divsd   %xmm15b, %xmm0b
    addsd   .Lone(%rip), %xmm0b
    movsd   %xmm0b, %xmm15c             /* ratio1 */

    movsd   %xmm12, %xmm15d
    addsd   .Ltau5eps(%rip), %xmm15d
    movsd   %xmm14d, %xmm0c
    divsd   %xmm15d, %xmm0c
    addsd   .Lone(%rip), %xmm0c          /* ratio2 */

    movsd   %xmm13, %xmm15e
    addsd   .Ltau5eps(%rip), %xmm15e
    movsd   %xmm14d, %xmm0d
    divsd   %xmm15e, %xmm0d
    addsd   .Lone(%rip), %xmm0d          /* ratio3 */

    /* alpha plus */
    movsd   %xmm15c, %xmm1b
    mulsd   .Lgp0(%rip), %xmm1b
    movsd   %xmm0c, %xmm2b
    mulsd   .Lgp1(%rip), %xmm2b
    movsd   %xmm0d, %xmm3b
    mulsd   .Lgp2(%rip), %xmm3b
    movsd   %xmm1b, %xmm4b
    addsd   %xmm2b, %xmm4b
    addsd   %xmm3b, %xmm4b                /* sum alpha+ */

    movsd   %xmm1b, %xmm5b
    divsd   %xmm4b, %xmm5b                /* omega+1 */
    movsd   %xmm2b, %xmm6b
    divsd   %xmm4b, %xmm6b                /* omega+2 */
    movsd   %xmm3b, %xmm7b
    divsd   %xmm4b, %xmm7b                /* omega+3 */

    /* qplus_sum = om1*P1+om2*P2+om3*P3 */
    movsd   %xmm5b, %xmm8b
    mulsd   %xmm5, %xmm8b
    movsd   %xmm6b, %xmm9b
    mulsd   %xmm6, %xmm9b
    addsd   %xmm9b, %xmm8b
    movsd   %xmm7b, %xmm10b
    mulsd   %xmm7, %xmm10b
    addsd   %xmm10b, %xmm8b                /* sum P in xmm8b */

    /* alpha minus */
    movsd   %xmm15c, %xmm1c
    mulsd   .Lgm0(%rip), %xmm1c
    movsd   %xmm0c, %xmm2c
    mulsd   .Lgm1(%rip), %xmm2c
    movsd   %xmm0d, %xmm3c
    mulsd   .Lgm2(%rip), %xmm3c
    movsd   %xmm1c, %xmm4c
    addsd   %xmm2c, %xmm4c
    addsd   %xmm3c, %xmm4c

    movsd   %xmm1c, %xmm5c
    divsd   %xmm4c, %xmm5c
    movsd   %xmm2c, %xmm6c
    divsd   %xmm4c, %xmm6c
    movsd   %xmm3c, %xmm7c
    divsd   %xmm4c, %xmm7c

    movsd   %xmm5c, %xmm8c
    mulsd   %xmm8, %xmm8c
    movsd   %xmm6c, %xmm9c
    mulsd   %xmm9, %xmm9c
    addsd   %xmm9c, %xmm8c
    movsd   %xmm7c, %xmm10c
    mulsd   %xmm10, %xmm10c
    addsd   %xmm10c, %xmm8c                 /* sum M in xmm8c */

    /* q+_C = f*sumP + (1-f)*q0 ; q-_C similarly */
    movsd   %xmm8b, %xmm1d
    mulsd   %xmm15, %xmm1d
    movsd   %xmm2, %xmm2d
    mulsd   %xmm14, %xmm2d
    addsd   %xmm2d, %xmm1d                 /* qplus_C */

    movsd   %xmm8c, %xmm3d
    mulsd   %xmm15, %xmm3d
    movsd   %xmm2, %xmm4d
    mulsd   %xmm14, %xmm4d
    addsd   %xmm4d, %xmm3d                 /* qminus_C */

    /* monotonicity check: (qp - q0)*(q0 - qm) <= 0 => both = q0 */
    movsd   %xmm1d, %xmm5d
    subsd   %xmm2, %xmm5d
    movsd   %xmm2, %xmm6d
    subsd   %xmm3d, %xmm6d
    mulsd   %xmm6d, %xmm5d
    xorpd   %xmm7d, %xmm7d
    comisd  %xmm7d, %xmm5d
    ja      .Lmono_ok
    movsd   %xmm2, %xmm1d
    movsd   %xmm2, %xmm3d
.Lmono_ok:

    /* store into qplus/qminus arrays at (C+1)*7+rdi */
    movq    %r15, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    addq    %rdi, %rax
    imulq   $8, %rax, %rax
    movsd   %xmm1d, (%rbx,%rax)
    movsd   %xmm3d, (%r11,%rax)

    incq    %rdi
    jmp     .Lvar_loop
.Lvar_done:

    incq    %r15
    jmp     .Lrecon_loop
.Lrecon_done:

    /* ---------- Phase 3: face loop, Riemann solve + viscosity ---------- */
    movq    0(%rsp), %r14      /* n */
    movq    8(%rsp), %r13      /* q */
    movq    16(%rsp), %rax
    movq    %rax, 16(%rsp)     /* shock (already there) */
    movq    72(%rsp), %rbx     /* qplus base */
    movq    80(%rsp), %r11     /* qminus base */
    movq    64(%rsp), %r9      /* flux out */
    movq    24(%rsp), %r8      /* hybrid */

    xorq    %r15, %r15         /* f = 0 */
.Lface_loop:
    cmpq    %r14, %r15
    jg      .Lface_done

    /* A = f-1, B = f. Index into qplus/qminus arrays: array index = cellC+1 */
    movq    %r15, %rax          /* f */
    /* qplus_A at array slot (f-1)+1 = f */
    movq    %r15, %rcx
    imulq   $7, %rcx, %rcx
    imulq   $8, %rcx, %rcx
    leaq    (%rbx,%rcx), %rsi   /* ptr to qplus_A (VL) */

    /* qminus_B at array slot f+1 */
    movq    %r15, %rcx
    incq    %rcx
    imulq   $7, %rcx, %rcx
    imulq   $8, %rcx, %rcx
    leaq    (%r11,%rcx), %rdx   /* ptr to qminus_B (VR) */

    /* load VL fields */
    movsd   O_RHO(%rsi), %xmm0   /* rhoL */
    movsd   O_U(%rsi), %xmm1     /* uL */
    movsd   O_V(%rsi), %xmm2     /* vL */
    movsd   O_W(%rsi), %xmm3     /* wL */
    movsd   O_P(%rsi), %xmm4     /* pL */
    movsd   O_G(%rsi), %xmm5     /* gammaL */
    movsd   O_EPS(%rsi), %xmm6   /* epsL */

    movsd   O_RHO(%rdx), %xmm8   /* rhoR */
    movsd   O_U(%rdx), %xmm9     /* uR */
    movsd   O_V(%rdx), %xmm10    /* vR */
    movsd   O_W(%rdx), %xmm11    /* wR */
    movsd   O_P(%rdx), %xmm12    /* pR */
    movsd   O_G(%rdx), %xmm13    /* gammaR */
    movsd   O_EPS(%rdx), %xmm14  /* epsR */

    /* clamp rho,p to mins */
    movsd   40(%rsp), %xmm15     /* smalldens */
    maxsd   %xmm15, %xmm0
    maxsd   %xmm15, %xmm8
    movsd   48(%rsp), %xmm15     /* smallpres */
    maxsd   %xmm15, %xmm4
    maxsd   %xmm15, %xmm12

    /* save all to stack scratch for easier reuse (spill) */
    sub     $256, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm8, 56(%rsp)
    movsd   %xmm9, 64(%rsp)
    movsd   %xmm10, 72(%rsp)
    movsd   %xmm11, 80(%rsp)
    movsd   %xmm12, 88(%rsp)
    movsd   %xmm13, 96(%rsp)
    movsd   %xmm14, 104(%rsp)

    /* tau check */
    movsd   32+32-32(%rsp), %xmm0  /* dummy to reset; will recompute below */
    movq    32(%rsp,%rsp,0), %rax  /* placeholder no-op removed */

    movsd   .Lzero(%rip), %xmm0
    movsd   32(%rsp), %xmm1       /* tiny stored earlier at frame+32 but now shifted; recompute via saved frame */
    /* NOTE: tiny/smalldens/smallpres were saved at outer frame offsets 32/40/48
       but we've pushed 256 bytes; adjust to (base_frame_offset + 256) */
    movsd   32+256(%rsp), %xmm1   /* tiny */

    movsd   0(%rsp), %xmm2        /* rhoL */
    movsd   56(%rsp), %xmm3        /* rhoR */
    movsd   32(%rsp), %xmm4        /* pL */
    movsd   88(%rsp), %xmm5        /* pR */

    xorq    %rax, %rax            /* zeroflag = 0 */

    /* check rhoL: 0<rhoL<tau */
    comisd  %xmm0, %xmm2
    jbe     .Lchk2
    comisd  %xmm1, %xmm2
    jae     .Lchk2
    movq    $1, %rax
.Lchk2:
    comisd  %xmm0, %xmm3
    jbe     .Lchk3
    comisd  %xmm1, %xmm3
    jae     .Lchk3
    movq    $1, %rax
.Lchk3:
    comisd  %xmm0, %xmm4
    jbe     .Lchk4
    comisd  %xmm1, %xmm4
    jae     .Lchk4
    movq    $1, %rax
.Lchk4:
    comisd  %xmm0, %xmm5
    jbe     .Lchk5
    comisd  %xmm1, %xmm5
    jae     .Lchk5
    movq    $1, %rax
.Lchk5:

    testq   %rax, %rax
    jnz     .Lzeroflux

    /* ---- full Riemann solve ---- */
    movsd   0(%rsp), %xmm0    /* rhoL */
    movsd   8(%rsp), %xmm1    /* uL */
    movsd   16(%rsp), %xmm2   /* vL */
    movsd   24(%rsp), %xmm3   /* wL */
    movsd   32(%rsp), %xmm4   /* pL */
    movsd   40(%rsp), %xmm5   /* gammaL */
    movsd   48(%rsp), %xmm6   /* epsL */

    movsd   56(%rsp), %xmm8   /* rhoR */
    movsd   64(%rsp), %xmm9   /* uR */
    movsd   72(%rsp), %xmm10  /* vR */
    movsd   80(%rsp), %xmm11  /* wR */
    movsd   88(%rsp), %xmm12  /* pR */
    movsd   96(%rsp), %xmm13  /* gammaR */
    movsd   104(%rsp), %xmm14 /* epsR */

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    divsd   %xmm0, %xmm15
    sqrtsd  %xmm15, %xmm15        /* cL */
    movsd   %xmm15, 112(%rsp)

    movsd   %xmm13, %xmm15
    mulsd   %xmm12, %xmm15
    divsd   %xmm8, %xmm15
    sqrtsd  %xmm15, %xmm15        /* cR */
    movsd   %xmm15, 120(%rsp)

    movsd   1*8(%rsp), %xmm15    /* uL */
    subsd   112(%rsp), %xmm15    /* uL-cL */
    movsd   %xmm15, 128(%rsp)    /* SL candidate 1 */

    movsd   64(%rsp), %xmm15     /* uR */
    subsd   120(%rsp), %xmm15    /* uR-cR */
    movsd   %xmm15, 136(%rsp)

    movsd   128(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)     /* SL */

    movsd   8(%rsp), %xmm15
    addsd   112(%rsp), %xmm15     /* uL+cL */
    movsd   %xmm15, 152(%rsp)

    movsd   64(%rsp), %xmm15
    addsd   120(%rsp), %xmm15     /* uR+cR */
    movsd   %xmm15, 160(%rsp)

    movsd   152(%rsp), %xmm0
    movsd   160(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 168(%rsp)      /* SR */

    /* Compute EL, ER */
    movsd   8(%rsp), %xmm0   /* uL */
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0            /* |u|^2 for L */
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   0(%rsp), %xmm0          /* 0.5*rhoL*|u|^2 */
    addsd   48(%rsp), %xmm0         /* + epsL */
    movsd   %xmm0, 176(%rsp)        /* EL */

    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   56(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)        /* ER */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
            (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   168(%rsp), %xmm0
    subsd   64(%rsp), %xmm0          /* SR-uR */
    movsd   %xmm0, 192(%rsp)
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0              /* rhoR*(SR-uR) */
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0               /* rhoR*uR*(SR-uR) */
    movsd   %xmm0, 200(%rsp)

    movsd   144(%rsp), %xmm0
    subsd   8(%rsp), %xmm0            /* SL-uL */
    movsd   %xmm0, 208(%rsp)
    movsd   0(%rsp), %xmm1
    mulsd   %xmm1, %xmm0               /* rhoL*(SL-uL) */
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0                /* rhoL*uL*(SL-uL) */
    movsd   %xmm0, 216(%rsp)

    movsd   200(%rsp), %xmm0
    subsd   216(%rsp), %xmm0
    addsd   32(%rsp), %xmm0            /* +pL */
    subsd   88(%rsp), %xmm0             /* -pR */
    movsd   %xmm0, 224(%rsp)            /* numerator */

    movsd   56(%rsp), %xmm0
    mulsd   192(%rsp), %xmm0            /* rhoR*(SR-uR) */
    movsd   0(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1            /* rhoL*(SL-uL) */
    subsd   %xmm1, %xmm0                /* denom */
    movsd   %xmm0, 232(%rsp)

    movsd   224(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)            /* qstar */

    /* NL = SL - uL, NR = SR - uR (already have SL-uL at 208, SR-uR at 192) */
    /* DL = SL - qstar, DR = SR - qstar */
    movsd   144(%rsp), %xmm0
    subsd   240(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)            /* DL */

    movsd   168(%rsp), %xmm0
    subsd   240(%rsp), %xmm0
    /* store DR beyond local scratch; extend stack usage by reusing more area:
       expand local scratch by writing into region we still control (we had 256 bytes; need more).
       We'll just use registers for DR instead. */
    movsd   %xmm0, %xmm9  /* reuse xmm9 register to hold DR, careful not to clobber uR usage after this point */

    /* pstar = rhoL*NL*(qstar-uL)+pL */
    movsd   240(%rsp), %xmm0
    subsd   8(%rsp), %xmm0               /* qstar-uL */
    movsd   0(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1              /* rhoL*NL */
    mulsd   %xmm1, %xmm0
    addsd   32(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)-256+256(%rsp) /* dummy to keep syntax; store at new slot */
    /* allocate more stack: we need room; extend by adding another sub earlier is complex.
       Instead store pstar in xmm reg kept live: */
    movsd   %xmm0, %xmm10   /* pstar kept in xmm10; uR,vR no longer needed in regs beyond now except via stack */

    /* Build FL (5 components) and store to local buffer region using remaining free regs/stack.
       FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    */
    movsd   0(%rsp), %xmm0      /* rhoL */
    movsd   8(%rsp), %xmm1      /* uL */
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 264(%rsp)     /* FL0 = rhoL*uL  -- need extra stack; we will enlarge frame below */

    /* We realize we need more scratch space. Enlarge now by subtracting extra 256 bytes
       BEFORE this point would have been cleaner, but to keep correctness, let's just
       allocate a big second scratch region right after entering face loop body, before any pushes.
       Given complexity, instead recompute everything using a bigger pre-reserved buffer: see .Lfacebuf below.
    */
    jmp     .Lface_big_path

.Lzeroflux:
    /* F^R = 0 for all 5 components; still apply viscosity after */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 264(%rsp)
    movsd   %xmm0, 272(%rsp)
    movsd   %xmm0, 280(%rsp)
    movsd   %xmm0, 288(%rsp)
    movsd   %xmm0, 296(%rsp)
    jmp     .Lface_visc

.Lface_big_path:
    /* Due to complexity, recompute the full HLLC flux carefully with ample stack space.
       Reset: allocate fresh 512-byte buffer to hold all needed scalars by names via offsets. */
    sub     $512, %rsp
    /* copy the primitive state again from original locations (now shifted by 512+256) */
    movsd   0+512(%rsp), %xmm0    /* this offset math: original vars were at [rsp_old+k];
                                      rsp_old = rsp_new+512. So var at rsp_old+k = rsp_new+512+k */
    /* We'll just redefine macros via direct offsets each time: BASE = 512 */
    /* rhoL */
    movsd   512+0(%rsp), %xmm0
    /* uL */
    movsd   512+8(%rsp), %xmm1
    /* vL */
    movsd   512+16(%rsp), %xmm2
    /* wL */
    movsd   512+24(%rsp), %xmm3
    /* pL */
    movsd   512+32(%rsp), %xmm4
    /* gammaL */
    movsd   512+40(%rsp), %xmm5
    /* epsL */
    movsd   512+48(%rsp), %xmm6
    /* rhoR */
    movsd   512+56(%rsp), %xmm7
    /* uR */
    movsd   512+64(%rsp), %xmm8
    /* vR */
    movsd   512+72(%rsp), %xmm9
    /* wR */
    movsd   512+80(%rsp), %xmm10
    /* pR */
    movsd   512+88(%rsp), %xmm11
    /* gammaR */
    movsd   512+96(%rsp), %xmm12
    /* epsR */
    movsd   512+104(%rsp), %xmm13

    /* store all primitives into new scratch at offsets 0.. for clarity */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm11, 88(%rsp)
    movsd   %xmm12, 96(%rsp)
    movsd   %xmm13, 104(%rsp)

    /* cL, cR */
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)       /* cL */

    movsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)       /* cR */

    movsd   8(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   120(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)       /* SL */

    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)       /* SR */

    /* EL, ER */
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   0(%rsp), %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)        /* EL */

    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   56(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)         /* ER */

    /* qstar */
    movsd   136(%rsp), %xmm0
    subsd   64(%rsp), %xmm0            /* SR-uR */
    movsd   %xmm0, 160(%rsp)
    movsd   56(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2                /* rhoR*uR*(SR-uR) */
    movsd   %xmm2, 168(%rsp)

    movsd   128(%rsp), %xmm0
    subsd   8(%rsp), %xmm0               /* SL-uL */
    movsd   %xmm0, 176(%rsp)
    movsd   0(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2                 /* rhoL*uL*(SL-uL) */
    movsd   %xmm2, 184(%rsp)

    movsd   168(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)              /* numerator */

    movsd   56(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   176(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)               /* denom */

    movsd   192(%rsp), %xmm0
    divsd   200(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)                /* qstar */

    /* NL, NR, DL, DR */
    movsd   176(%rsp), %xmm0                /* SL-uL = NL */
    movsd   %xmm0, 216(%rsp)
    movsd   160(%rsp), %xmm0                /* SR-uR = NR */
    movsd   %xmm0, 224(%rsp)

    movsd   128(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)                 /* DL */

    movsd   136(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)                  /* DR */

    /* pstar = rhoL*NL*(qstar-uL)+pL */
    movsd   208(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 248(%rsp)                   /* pstar */

    /* FL components -> 256..296 */
    movsd   0(%rsp), %xmm0      /* rhoL */
    movsd   8(%rsp), %xmm1      /* uL */
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 256(%rsp)    /* FL0 */

    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   32(%rsp), %xmm3
    movsd   %xmm3, 264(%rsp)    /* FL1 */

    movsd   %xmm2, %xmm3
    mulsd   16(%rsp), %xmm3
    movsd   %xmm3, 272(%rsp)    /* FL2 */

    movsd   %xmm2, %xmm3
    mulsd   24(%rsp), %xmm3
    movsd   %xmm3, 280(%rsp)    /* FL3 */

    movsd   144(%rsp), %xmm3
    addsd   32(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 288(%rsp)     /* FL4 */

    /* FR components -> 296..336 */
    movsd   56(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 296(%rsp)     /* FR0 */

    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   88(%rsp), %xmm3
    movsd   %xmm3, 304(%rsp)     /* FR1 */

    movsd   %xmm2, %xmm3
    mulsd   72(%rsp), %xmm3
    movsd   %xmm3, 312(%rsp)     /* FR2 */

    movsd   %xmm2, %xmm3
    mulsd   80(%rsp), %xmm3
    movsd   %xmm3, 320(%rsp)     /* FR3 */

    movsd   152(%rsp), %xmm3
    addsd   88(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 328(%rsp)     /* FR4 */

    /* UL, UR for the (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) hybrid branch, and
       U*L, U*R for standard HLLC star states.
       UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
       UR likewise.
    */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)      /* UL0 */
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)      /* UL1 */
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)       /* UL2 */
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)        /* UL3 */
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)         /* UL4 = EL */

    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)         /* UR4 = ER */

    /* U*L: rho*L = rhoL*NL/DL ; mom = rhostarL*qstar ; ymom = rhoL*vL*NL/DL ; zmom = rhoL*wL*NL/DL
       E*L = (EL*NL + pstar*qstar - pL*uL)/DL */
    movsd   0(%rsp), %xmm0
    mulsd   216(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)          /* rhostarL */

    movsd   %xmm0, %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 424(%rsp)           /* momstarL */

    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    mulsd   216(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)            /* ystarL */

    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   216(%rsp), %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)             /* zstarL */

    movsd   144(%rsp), %xmm0
    mulsd   216(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   232(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)              /* Estarl */

    /* U*R similarly using NR, DR, rhoR,vR,wR,ER,pR,uR */
    movsd   56(%rsp), %xmm0
    mulsd   224(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)               /* rhostarR */

    movsd   %xmm0, %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 464(%rsp)

    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   224(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)

    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   224(%rsp), %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)

    movsd   152(%rsp), %xmm0
    mulsd   224(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   240(%rsp), %xmm0
    movsd   %xmm0, 488(%rsp)

    /* now select flux based on SL, SR, qstar, hybrid, shock */
    movq    24+512+256(%rsp), %rax    /* hybrid; recompute via original frame offset */
    /* Simplify: reload hybrid directly from our saved outer frame copy at [orig 24(%rsp)] which
       is now at offset 24+256+512 relative to current rsp (two subs of 256 and 512 after it). */
    movq    24+256+512(%rsp), %rax

    /* compute H: shock_A !=0 or shock_B !=0 ; shock array pointer at outer frame + same extra offset */
    movq    16+256+512(%rsp), %rbx    /* shock pointer */
    /* f index still in r15, but r15 may have been clobbered? It's callee-saved reg, untouched by our code. */
    movq    %r15, %rcx                 /* f */
    /* shock_A = shock[f-1+1] = shock[f], shock_B = shock[f+1] */
    movslq  (%rbx,%rcx,4), %rdx        /* shock[f] = shock_A (long is 8 bytes though!) */
    /* shock elements are 'long' (8 bytes) per problem statement */
    movq    (%rbx,%rcx,8), %rdx
    movq    %rcx, %rsi
    incq    %rsi
    movq    (%rbx,%rsi,8), %rdi
    orq     %rdi, %rdx
    movq    %rdx, %r12                 /* H flag (nonzero if either shock) */

    movsd   128(%rsp), %xmm0            /* SL */
    movsd   136(%rsp), %xmm1            /* SR */
    xorpd   %xmm2, %xmm2

    testq   %rax, %rax
    jz      .Lstd_riemann
    testq   %r12, %r12
    jz      .Lstd_riemann

    /* hybrid HLL branch */
    comisd  %xmm2, %xmm0
    ja      .Lh_FL
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm1
    jb      .Lh_FR
    /* HLL average */
    movq    $0, %rcx
.Lh_avg_loop:
    cmpq    $5, %rcx
    jge     .Lh_avg_done
    movsd   256(%rsp,%rcx,8), %xmm4     /* FL_i */
    movsd   296(%rsp,%rcx,8), %xmm5     /* FR_i */
    movsd   336(%rsp,%rcx,8), %xmm6     /* UL_i */
    movsd   376(%rsp,%rcx,8), %xmm7     /* UR_i */

    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8                /* SR*FL */
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9                /* SL*FR */
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9                 /* UR-UL */
    movsd   %xmm1, %xmm10
    mulsd   %xmm0, %xmm10                /* SR*SL */
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm1, %xmm10
    subsd   %xmm0, %xmm10                  /* SR-SL */
    divsd   %xmm10, %xmm8
    movsd   %xmm8, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_avg_loop
.Lh_avg_done:
    jmp     .Lflux_selected

.Lh_FL:
    movq    $0, %rcx
.Lh_FL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_FL_loop

.Lh_FR:
    movq    $0, %rcx
.Lh_FR_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lh_FR_loop

.Lstd_riemann:
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jae     .Ls_FL
    /* SL<0 */
    movsd   208(%rsp), %xmm3            /* qstar */
    comisd  %xmm2, %xmm3
    jae     .Ls_starL
    /* qstar<0 */
    comisd  %xmm2, %xmm1
    jae     .Ls_starR
    /* SR<0 too */
    movq    $0, %rcx
.Ls_FR2_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_FR2_loop

.Ls_FL:
    movq    $0, %rcx
.Ls_FL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_FL_loop

.Ls_starL:
    /* F = FL + SL*(UstarL - UL) */
    movq    $0, %rcx
.Ls_starL_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   256(%rsp,%rcx,8), %xmm4     /* FL_i */
    movsd   416(%rsp,%rcx,8), %xmm5     /* UstarL_i */
    movsd   336(%rsp,%rcx,8), %xmm6     /* UL_i */
    subsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5                /* SL*(diff) */
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_starL_loop

.Ls_starR:
    /* F = FR + SR*(UstarR - UR) */
    movq    $0, %rcx
.Ls_starR_loop:
    cmpq    $5, %rcx
    jge     .Lflux_selected
    movsd   296(%rsp,%rcx,8), %xmm4
    movsd   456(%rsp,%rcx,8), %xmm5
    movsd   376(%rsp,%rcx,8), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 496(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Ls_starR_loop

.Lflux_selected:
    /* copy 496..536 into 264..296+? Actually final location: put into 264(%rsp) slot area
       used by outer code before the two sub $512/$256 (i.e., at +512 offset). */
    movq    $0, %rcx
.Lcopyfinal_loop:
    cmpq    $5, %rcx
    jge     .Lcopyfinal_done
    movsd   496(%rsp,%rcx,8), %xmm4
    movsd   %xmm4, 512+264(%rsp,%rcx,8)
    incq    %rcx
    jmp     .Lcopyfinal_loop
.Lcopyfinal_done:

    add     $512, %rsp
    jmp     .Lface_visc

.Lface_visc:
    /* Artificial viscosity using unreconstructed cells A=f-1, B=f from q array.
       nu = cvisc * max(uA-uB, 0)
       Wc = (rho, rho*u, Ev) but momentum y,z and energy per spec: W_C = (rho, rho*u, Ev)? 
       Actually spec says W_C = (rho_C, rho_C u_C, E^v_C) -- only 3 components given but flux has 5.
       We apply nu*(W_A - W_B) to mass and x-momentum and energy components (0,1,4);
       y,z momentum (components 2,3) get zero viscosity addition since W only has 3 entries.
    */
    movq    8(%rsp), %r13           /* q base (outer frame, offset 8 valid since no extra subs now) */
    movq    %r15, %rax               /* f */
    /* cell A = f-1 -> index A+4 = f+3 */
    leaq    3(%rax), %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r13,%rcx), %rsi         /* ptr cell A */
    /* cell B = f -> index B+4 = f+4 */
    leaq    4(%rax), %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r13,%rcx), %rdx          /* ptr cell B */

    movsd   O_RHO(%rsi), %xmm0   /* rhoA */
    movsd   O_U(%rsi), %xmm1     /* uA */
    movsd   O_V(%rsi), %xmm2
    movsd   O_W(%rsi), %xmm3
    movsd   O_EPS(%rsi), %xmm4

    movsd   O_RHO(%rdx), %xmm5   /* rhoB */
    movsd   O_U(%rdx), %xmm6
    movsd   O_V(%rdx), %xmm7
    movsd   O_W(%rdx), %xmm8
    movsd   O_EPS(%rdx), %xmm9

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10         /* uA-uB */
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10         /* max(uA-uB,0) */
    movsd   56(%rsp), %xmm12       /* cvisc */
    mulsd   %xmm12, %xmm10          /* nu */

    /* EvA = 0.5*rhoA*|uA|^2+epsA ; EvB similarly */
    movsd   %xmm1, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    addsd   %xmm4, %xmm13            /* EvA */

    movsd   %xmm6, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm8, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    mulsd   %xmm5, %xmm14
    addsd   %xmm9, %xmm14              /* EvB */

    /* WA0=rhoA, WA1=rhoA*uA, WA4=EvA ; WB similarly */
    movsd   %xmm0, %xmm0b2
    /* mass */
    movsd   %xmm0, %xmm3b2
    subsd   %xmm5, %xmm3b2
    mulsd   %xmm10, %xmm3b2
    movsd   %xmm3b2, 264+8*0(%rsp)      /* delta flux0, stored temp */

    movsd   %xmm0, %xmm4b2
    mulsd   %xmm1, %xmm4b2
    movsd   %xmm5, %xmm5b2
    mulsd   %xmm6, %xmm5b2
    subsd   %xmm5b2, %xmm4b2
    mulsd   %xmm10, %xmm4b2
    movsd   %xmm4b2, 264+8*1(%rsp)       /* delta flux1 */

    movsd   %xmm13, %xmm6b2
    subsd   %xmm14, %xmm6b2
    mulsd   %xmm10, %xmm6b2
    movsd   %xmm6b2, 264+8*4(%rsp)       /* delta flux4 */

    /* add deltas to flux at 264,272,.. (only comp0,1,4; comps2,3 unaffected) */
    movq    64(%rsp), %r9
    movq    %r15, %rax
    imulq   $5, %rax, %rax
    imulq   $8, %rax, %rax

    movsd   264+0(%rsp), %xmm0
    movsd   264+8*1(%rsp), %xmm1
    movsd   264+8*4(%rsp), %xmm2

    /* current (pre-viscosity) flux values were stored at 264(%rsp).. by Riemann stage.
       But we just overwrote 264/272/296-ish with deltas above! Need separate temp area. */
    /* Correction: use a disjoint scratch region to avoid clobbering the actual flux values. */
    jmp     .Lvisc_fixed

.Lvisc_fixed:
    /* Recompute properly: read the already-finalized Riemann flux from 264(%rsp)+0..4*8
       BUT we clobbered those same bytes with deltas. To fix, we instead directly add delta
       to the output array now, reading flux-so-far from the output array itself: we haven't
       written to flux[] yet! The Riemann result sits in local scratch 264.. only if not zero-path;
       zero-path wrote to 264.. too (the .Lzeroflux branch). So at this point (post zero or post Riemann),
       the finalized pre-viscosity flux for this face is in scratch at 264(%rsp)+comp*8 - EXCEPT
       we just clobbered comp0,1,4 with delta values. Let's redo cleanly: */

    /* Load delta values we computed (still in xmm0,1,2 before they were overwritten -- they ARE
       the delta values currently sitting at 264+0,264+8,264+32). We need original flux too.
       Since we overwrote them, recompute original flux is impossible now. To fix correctness,
       store deltas in different offsets from the start. */

    /* --- Patch: use offsets 480.. for deltas instead, redo the three delta stores --- */
    jmp     .Lvisc_redo

.Lvisc_redo:
    /* Recompute nu and EvA/EvB and deltas fresh (cheap), storing deltas at 480,488,...,504 */
    movsd   O_RHO(%rsi), %xmm0
    movsd   O_U(%rsi), %xmm1
    movsd   O_V(%rsi), %xmm2
    movsd   O_W(%rsi), %xmm3
    movsd   O_EPS(%rsi), %xmm4
    movsd   O_RHO(%rdx), %xmm5
    movsd   O_U(%rdx), %xmm6
    movsd   O_V(%rdx), %xmm7
    movsd   O_W(%rdx), %xmm8
    movsd   O_EPS(%rdx), %xmm9

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   56(%rsp), %xmm12
    mulsd   %xmm12, %xmm10            /* nu */

    movsd   %xmm1, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    addsd   %xmm4, %xmm13              /* EvA */

    movsd   %xmm6, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm8, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    mulsd   %xmm5, %xmm14
    addsd   %xmm9, %xmm14                /* EvB */

    movsd   %xmm0, %xmm15
    subsd   %xmm5, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 480(%rsp)             /* d_mass */

    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm5, %xmm0b3
    mulsd   %xmm6, %xmm0b3
    subsd   %xmm0b3, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 488(%rsp)              /* d_xmom */

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 496(%rsp)               /* d_energy */

    /* final write to flux output */
    movq    64(%rsp), %r9
    movq    %r15, %rax
    imulq   $5, %rax, %rax
    imulq   $8, %rax, %rax

    movsd   264(%rsp), %xmm0
    addsd   480(%rsp), %xmm0
    movsd   %xmm0, (%r9,%rax)

    movsd   272(%rsp), %xmm1
    addsd   488(%rsp), %xmm1
    movsd   %xmm1, 8(%r9,%rax)

    movsd   280(%rsp), %xmm2
    movsd   %xmm2, 16(%r9,%rax)

    movsd   288(%rsp), %xmm3
    movsd   %xmm3, 24(%r9,%rax)

    movsd   296(%rsp), %xmm4
    addsd   496(%rsp), %xmm4
    movsd   %xmm4, 32(%r9,%rax)

    add     $256, %rsp

    incq    %r15
    jmp     .Lface_loop

.Lface_done:
    /* free scratch region and restore */
    movq    96(%rsp), %rax     /* unused now */
    movq    0(%rsp), %rax
    addq    $2, %rax
    imulq   $15, %rax, %rax
    imulq   $8, %rax, %rax
    addq    $63, %rax
    andq    $-64, %rax
    addq    %rax, %rsp

    addq    $112, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
.Lfourmul:
    .double 4.0
.Lthreemul:
    .double 3.0
