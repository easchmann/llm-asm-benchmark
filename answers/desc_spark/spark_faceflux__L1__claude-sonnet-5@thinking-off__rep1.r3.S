/* spark_faceflux.S
 * x86-64 SysV ABI, AT&T syntax, GNU assembler.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

#define RHO 0
#define U   8
#define V   16
#define W   24
#define P   32
#define GAM 40
#define RE  48
#define CSZ 56

#define FR_N         -8
#define FR_Q         -16
#define FR_SHOCK     -24
#define FR_HYBRID    -32
#define FR_FLUX      -40
#define FR_TINY      -48
#define FR_SMALLDENS -56
#define FR_SMALLPRES -64
#define FR_CVISC     -72
#define FR_FLATB     -80
#define FR_LEFTB     -88
#define FR_RIGHTB    -96
#define FR_NC        -104
#define FR_SAVERSP   -112

/* scratch area starts well below fixed fields; each slot is 8 bytes.
   We use indices 0..255 -> bytes -256 .. -2296 roughly. Give generous room. */
#define FR_T0        -256

#define FIXED_FRAME_SIZE 4096   /* plenty of room for fixed fields + scratch */

#define SC(n) (FR_T0 - 8*(n))

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %r11          /* save original rsp (after pushes) */
    sub     $FIXED_FRAME_SIZE, %rsp
    and     $-32, %rsp
    mov     %rsp, %rbp
    mov     %r11, FR_SAVERSP(%rbp)

    mov     %rdi, FR_N(%rbp)
    mov     %rsi, FR_Q(%rbp)
    mov     %rdx, FR_SHOCK(%rbp)
    mov     %rcx, FR_HYBRID(%rbp)
    mov     %r8,  FR_FLUX(%rbp)
    movsd   %xmm0, FR_TINY(%rbp)
    movsd   %xmm1, FR_SMALLDENS(%rbp)
    movsd   %xmm2, FR_SMALLPRES(%rbp)
    movsd   %xmm3, FR_CVISC(%rbp)

    mov     %rdi, %rax
    add     $2, %rax
    mov     %rax, FR_NC(%rbp)

    /* dynamic allocation: flat(nc*8) + left(nc*56) + right(nc*56) */
    mov     %rax, %r10
    shl     $3, %rax
    mov     %rax, %r13            /* flat bytes */
    mov     %r10, %rax
    imul    $56, %rax, %rax
    mov     %rax, %r14            /* left/right bytes each */

    mov     %r13, %rax
    add     %r14, %rax
    add     %r14, %rax
    add     $63, %rax
    and     $-32, %rax
    sub     %rax, %rsp
    mov     %rsp, %rax
    mov     %rax, FR_FLATB(%rbp)
    lea     (%rax,%r13), %rax
    mov     %rax, FR_LEFTB(%rbp)
    mov     FR_FLATB(%rbp), %rax
    add     %r13, %rax
    add     %r14, %rax
    mov     %rax, FR_RIGHTB(%rbp)

    /* ================= Step 1: flattening ================= */
    mov     $-1, %r15
.flat_loop:
    cmp     FR_N(%rbp), %r15
    jg      .flat_done

    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, SC(0)           /* m */

    mov     %r15, %r13
    dec     %r13
    mov     $0, %r12
.flat_jloop:
    mov     FR_Q(%rbp), %rbx
    mov     %r13, %rax
    add     $4, %rax
    imul    $56, %rax, %rax
    add     %rbx, %rax             /* ptr to cell j */

    movsd   P+56(%rax), %xmm0
    movsd   P-56(%rax), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, SC(1)           /* d1 */

    movsd   P+112(%rax), %xmm1
    movsd   P-112(%rax), %xmm2
    subsd   %xmm2, %xmm1
    andpd   .Labsmask(%rip), %xmm1  /* d2 */
    movsd   .Ltiny99(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, SC(2)

    movsd   SC(1), %xmm0
    movsd   SC(2), %xmm1
    divsd   %xmm1, %xmm0           /* beta */
    movsd   %xmm0, SC(3)

    movsd   GAM(%rax), %xmm0
    mulsd   P(%rax), %xmm0
    movsd   SC(1), %xmm1
    divsd   %xmm0, %xmm1           /* z */
    movsd   %xmm1, SC(4)

    movsd   .Lp85(%rip), %xmm0
    subsd   SC(3), %xmm0
    movsd   .Linv10(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0           /* g */
    movsd   %xmm0, SC(5)

    movsd   U+56(%rax), %xmm0
    movsd   U-56(%rax), %xmm1
    comisd  %xmm1, %xmm0
    jae     .flat_gfull

    movsd   .Lp75(%rip), %xmm0
    subsd   SC(4), %xmm0
    movsd   .Linv2(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0           /* g2 */
    movsd   SC(5), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SC(5)
    jmp     .flat_gdone
.flat_gfull:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, SC(5)
.flat_gdone:
    movsd   SC(0), %xmm0
    movsd   SC(5), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SC(0)

    inc     %r13
    inc     %r12
    cmp     $3, %r12
    jl      .flat_jloop

    mov     FR_FLATB(%rbp), %rax
    mov     %r15, %rcx
    inc     %rcx
    imul    $8, %rcx, %rcx
    movsd   SC(0), %xmm0
    movsd   %xmm0, (%rax,%rcx)

    inc     %r15
    jmp     .flat_loop
.flat_done:

    /* ================= Step 2: face states ================= */
    mov     $-1, %r15
.face_cloop:
    cmp     FR_N(%rbp), %r15
    jg      .face_done

    mov     $0, %r12
.face_kloop:
    mov     FR_Q(%rbp), %rbx
    mov     %r15, %rax
    sub     $2, %rax
    add     $4, %rax
    imul    $56, %rax, %rax
    add     %rbx, %rax
    mov     %r12, %rcx
    imul    $8, %rcx, %rcx
    add     %rcx, %rax             /* ptr to field k of cell c-2 */

    movsd   (%rax), %xmm0
    movsd   %xmm0, SC(10)          /* s0 */
    movsd   56(%rax), %xmm0
    movsd   %xmm0, SC(11)          /* s1 */
    movsd   112(%rax), %xmm0
    movsd   %xmm0, SC(12)          /* s2 */
    movsd   168(%rax), %xmm0
    movsd   %xmm0, SC(13)          /* s3 */
    movsd   224(%rax), %xmm0
    movsd   %xmm0, SC(14)          /* s4 */

    /* b1 */
    movsd   SC(10), %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(11), %xmm1
    subsd   %xmm1, %xmm0
    addsd   SC(12), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .L13_12(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   SC(10), %xmm1
    movsd   .Lfour(%rip), %xmm2
    mulsd   SC(11), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .Lthree(%rip), %xmm2
    mulsd   SC(12), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(20)          /* b1 */

    /* b2 */
    movsd   SC(11), %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(12), %xmm1
    subsd   %xmm1, %xmm0
    addsd   SC(13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .L13_12(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   SC(11), %xmm1
    subsd   SC(13), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(21)          /* b2 */

    /* b3 */
    movsd   SC(12), %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(13), %xmm1
    subsd   %xmm1, %xmm0
    addsd   SC(14), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .L13_12(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lthree(%rip), %xmm1
    mulsd   SC(12), %xmm1
    movsd   .Lfour(%rip), %xmm2
    mulsd   SC(13), %xmm2
    subsd   %xmm2, %xmm1
    addsd   SC(14), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(22)          /* b3 */

    movsd   SC(20), %xmm0
    subsd   SC(22), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, SC(23)          /* tau */

    movsd   .Leps36(%rip), %xmm1
    movsd   SC(20), %xmm0
    addsd   %xmm1, %xmm0
    movsd   SC(23), %xmm2
    divsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, SC(24)          /* c1 */

    movsd   SC(21), %xmm0
    addsd   %xmm1, %xmm0
    movsd   SC(23), %xmm2
    divsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, SC(25)          /* c2 */

    movsd   SC(22), %xmm0
    addsd   %xmm1, %xmm0
    movsd   SC(23), %xmm2
    divsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm0, %xmm2
    movsd   %xmm2, SC(26)          /* c3 */

    /* right weights */
    movsd   .Lp1(%rip), %xmm0
    mulsd   SC(24), %xmm0
    movsd   %xmm0, SC(30)          /* a1 */
    movsd   .Lp6(%rip), %xmm0
    mulsd   SC(25), %xmm0
    movsd   %xmm0, SC(31)          /* a2 */
    movsd   .Lp3(%rip), %xmm0
    mulsd   SC(26), %xmm0
    movsd   %xmm0, SC(32)          /* a3 */
    movsd   SC(30), %xmm0
    addsd   SC(31), %xmm0
    addsd   SC(32), %xmm0
    movsd   %xmm0, SC(33)          /* sum */
    movsd   SC(30), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(34)          /* w1 */
    movsd   SC(31), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(35)          /* w2 */
    movsd   SC(32), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(36)          /* w3 */

    movsd   .Ltwo(%rip), %xmm0
    mulsd   SC(10), %xmm0
    movsd   .Lseven(%rip), %xmm1
    mulsd   SC(11), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Leleven(%rip), %xmm1
    mulsd   SC(12), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(34), %xmm0
    movsd   %xmm0, SC(40)          /* r accum */

    movsd   SC(11), %xmm0
    xorpd   .Lsignmask(%rip), %xmm0
    movsd   .Lfive(%rip), %xmm1
    mulsd   SC(12), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(13), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(35), %xmm0
    movsd   SC(40), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(40)

    movsd   .Ltwo(%rip), %xmm0
    mulsd   SC(12), %xmm0
    movsd   .Lfive(%rip), %xmm1
    mulsd   SC(13), %xmm1
    addsd   %xmm1, %xmm0
    subsd   SC(14), %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(36), %xmm0
    movsd   SC(40), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(40)          /* r final */

    /* left weights */
    movsd   .Lp3(%rip), %xmm0
    mulsd   SC(24), %xmm0
    movsd   %xmm0, SC(30)
    movsd   .Lp6(%rip), %xmm0
    mulsd   SC(25), %xmm0
    movsd   %xmm0, SC(31)
    movsd   .Lp1(%rip), %xmm0
    mulsd   SC(26), %xmm0
    movsd   %xmm0, SC(32)
    movsd   SC(30), %xmm0
    addsd   SC(31), %xmm0
    addsd   SC(32), %xmm0
    movsd   %xmm0, SC(33)
    movsd   SC(30), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(34)
    movsd   SC(31), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(35)
    movsd   SC(32), %xmm0
    divsd   SC(33), %xmm0
    movsd   %xmm0, SC(36)

    movsd   SC(10), %xmm0
    xorpd   .Lsignmask(%rip), %xmm0
    movsd   .Lfive(%rip), %xmm1
    mulsd   SC(11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(12), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(34), %xmm0
    movsd   %xmm0, SC(41)          /* l accum */

    movsd   .Ltwo(%rip), %xmm0
    mulsd   SC(11), %xmm0
    movsd   .Lfive(%rip), %xmm1
    mulsd   SC(12), %xmm1
    addsd   %xmm1, %xmm0
    subsd   SC(13), %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(35), %xmm0
    movsd   SC(41), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(41)

    movsd   .Leleven(%rip), %xmm0
    mulsd   SC(12), %xmm0
    movsd   .Lseven(%rip), %xmm1
    mulsd   SC(13), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Ltwo(%rip), %xmm1
    mulsd   SC(14), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   SC(36), %xmm0
    movsd   SC(41), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(41)          /* l final */

    /* flattening */
    mov     FR_FLATB(%rbp), %rbx
    mov     %r15, %rcx
    inc     %rcx
    imul    $8, %rcx, %rcx
    movsd   (%rbx,%rcx), %xmm0
    movsd   %xmm0, SC(42)          /* flat */
    movsd   .Lone(%rip), %xmm0
    subsd   SC(42), %xmm0
    movsd   %xmm0, SC(43)          /* 1-flat */

    movsd   SC(40), %xmm0
    mulsd   SC(42), %xmm0
    movsd   SC(12), %xmm1
    mulsd   SC(43), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(44)          /* r */

    movsd   SC(41), %xmm0
    mulsd   SC(42), %xmm0
    movsd   SC(12), %xmm1
    mulsd   SC(43), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(45)          /* l */

    movsd   SC(44), %xmm0
    subsd   SC(12), %xmm0
    movsd   SC(12), %xmm1
    subsd   SC(45), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .face_noclip
    movsd   SC(12), %xmm0
    movsd   %xmm0, SC(44)
    movsd   %xmm0, SC(45)
.face_noclip:

    mov     FR_RIGHTB(%rbp), %rbx
    mov     %r15, %rcx
    inc     %rcx
    imul    $56, %rcx, %rcx
    mov     %r12, %rdx
    imul    $8, %rdx, %rdx
    add     %rdx, %rcx
    movsd   SC(44), %xmm0
    movsd   %xmm0, (%rbx,%rcx)

    mov     FR_LEFTB(%rbp), %rbx
    movsd   SC(45), %xmm0
    movsd   %xmm0, (%rbx,%rcx)

    inc     %r12
    cmp     $7, %r12
    jl      .face_kloop

    /* clamp rho,p */
    mov     %r15, %rcx
    inc     %rcx
    imul    $56, %rcx, %rcx

    mov     FR_RIGHTB(%rbp), %rbx
    lea     (%rbx,%rcx), %r8
    movsd   RHO(%r8), %xmm0
    movsd   FR_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, RHO(%r8)
    movsd   P(%r8), %xmm0
    movsd   FR_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, P(%r8)

    mov     FR_LEFTB(%rbp), %rbx
    lea     (%rbx,%rcx), %r8
    movsd   RHO(%r8), %xmm0
    movsd   FR_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, RHO(%r8)
    movsd   P(%r8), %xmm0
    movsd   FR_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, P(%r8)

    inc     %r15
    jmp     .face_cloop
.face_done:

    /* ================= Step 3+4: Riemann + viscosity ================= */
    mov     $0, %r15
.riemann_loop:
    cmp     FR_N(%rbp), %r15
    jg      .riemann_all_done

    mov     FR_RIGHTB(%rbp), %rax
    mov     %r15, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rax,%rcx), %r8        /* L */

    mov     FR_LEFTB(%rbp), %rax
    mov     %r15, %rcx
    inc     %rcx
    imul    $56, %rcx, %rcx
    lea     (%rax,%rcx), %r9        /* R */

    /* tiny check */
    movsd   FR_TINY(%rbp), %xmm8
    xorpd   %xmm9, %xmm9
    mov     $0, %r10d

    movsd   RHO(%r8), %xmm0
    comisd  %xmm9, %xmm0
    jbe     1f
    comisd  %xmm8, %xmm0
    jae     1f
    mov     $1, %r10d
1:
    movsd   RHO(%r9), %xmm0
    comisd  %xmm9, %xmm0
    jbe     2f
    comisd  %xmm8, %xmm0
    jae     2f
    mov     $1, %r10d
2:
    movsd   P(%r8), %xmm0
    comisd  %xmm9, %xmm0
    jbe     3f
    comisd  %xmm8, %xmm0
    jae     3f
    mov     $1, %r10d
3:
    movsd   P(%r9), %xmm0
    comisd  %xmm9, %xmm0
    jbe     4f
    comisd  %xmm8, %xmm0
    jae     4f
    mov     $1, %r10d
4:
    cmp     $1, %r10d
    je      .riemann_zero

    /* c_L, c_R, SL, SR, E_L, E_R */
    movsd   GAM(%r8), %xmm0
    mulsd   P(%r8), %xmm0
    divsd   RHO(%r8), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, SC(70)           /* c_L */

    movsd   GAM(%r9), %xmm0
    mulsd   P(%r9), %xmm0
    divsd   RHO(%r9), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, SC(71)           /* c_R */

    movsd   U(%r8), %xmm0
    subsd   SC(70), %xmm0
    movsd   U(%r9), %xmm1
    subsd   SC(71), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SC(72)           /* SL */

    movsd   U(%r8), %xmm0
    addsd   SC(70), %xmm0
    movsd   U(%r9), %xmm1
    addsd   SC(71), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SC(73)           /* SR */

    movsd   U(%r8), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   V(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   W(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   RHO(%r8), %xmm0
    addsd   RE(%r8), %xmm0
    movsd   %xmm0, SC(74)           /* E_L */

    movsd   U(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   V(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   W(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   RHO(%r9), %xmm0
    addsd   RE(%r9), %xmm0
    movsd   %xmm0, SC(75)           /* E_R */

    /* FL into SC(80..84) */
    movsd   RHO(%r8), %xmm0
    movsd   U(%r8), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, SC(80)
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   P(%r8), %xmm3
    movsd   %xmm3, SC(81)
    movsd   V(%r8), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, SC(82)
    movsd   W(%r8), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, SC(83)
    movsd   SC(74), %xmm5
    addsd   P(%r8), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, SC(84)

    /* FR into SC(110..114) */
    movsd   RHO(%r9), %xmm0
    movsd   U(%r9), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, SC(110)
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   P(%r9), %xmm3
    movsd   %xmm3, SC(111)
    movsd   V(%r9), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, SC(112)
    movsd   W(%r9), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, SC(113)
    movsd   SC(75), %xmm5
    addsd   P(%r9), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, SC(114)

    /* UL into SC(120..124), UR into SC(130..134) */
    movsd   RHO(%r8), %xmm0
    movsd   %xmm0, SC(120)
    movsd   U(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(121)
    movsd   V(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(122)
    movsd   W(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(123)
    movsd   SC(74), %xmm1
    movsd   %xmm1, SC(124)

    movsd   RHO(%r9), %xmm0
    movsd   %xmm0, SC(130)
    movsd   U(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(131)
    movsd   V(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(132)
    movsd   W(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(133)
    movsd   SC(75), %xmm1
    movsd   %xmm1, SC(134)

    /* decide: hybrid-shock branch? */
    mov     FR_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .std_branch

    mov     FR_SHOCK(%rbp), %rax
    mov     %r15, %rcx
    mov     (%rax,%rcx,8), %rdx       /* shock[f]   = cell f-1 */
    mov     %r15, %rcx
    inc     %rcx
    mov     (%rax,%rcx,8), %rcx       /* shock[f+1] = cell f */
    or      %rdx, %rcx
    jz      .std_branch

    /* ---- hybrid HLL branch ---- */
    xorpd   %xmm0, %xmm0
    movsd   SC(72), %xmm1               /* SL */
    comisd  %xmm0, %xmm1
    ja      .use_FL
    movsd   SC(73), %xmm1               /* SR */
    comisd  %xmm0, %xmm1
    jb      .use_FR

    /* HLL blend: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   SC(73), %xmm7                /* SR */
    movsd   SC(72), %xmm6                /* SL */
    movsd   %xmm7, %xmm5
    subsd   %xmm6, %xmm5
    movsd   %xmm5, SC(90)                /* SR - SL */
    movsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, SC(91)                /* SR*SL */

    /* component 0 */
    movsd   SC(80), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   SC(110), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   SC(130), %xmm2
    subsd   SC(120), %xmm2
    mulsd   SC(91), %xmm2
    addsd   %xmm2, %xmm0
    divsd   SC(90), %xmm0
    movsd   %xmm0, SC(60)

    movsd   SC(81), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   SC(111), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   SC(131), %xmm2
    subsd   SC(121), %xmm2
    mulsd   SC(91), %xmm2
    addsd   %xmm2, %xmm0
    divsd   SC(90), %xmm0
    movsd   %xmm0, SC(61)

    movsd   SC(82), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   SC(112), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   SC(132), %xmm2
    subsd   SC(122), %xmm2
    mulsd   SC(91), %xmm2
    addsd   %xmm2, %xmm0
    divsd   SC(90), %xmm0
    movsd   %xmm0, SC(62)

    movsd   SC(83), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   SC(113), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   SC(133), %xmm2
    subsd   SC(123), %xmm2
    mulsd   SC(91), %xmm2
    addsd   %xmm2, %xmm0
    divsd   SC(90), %xmm0
    movsd   %xmm0, SC(63)

    movsd   SC(84), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   SC(114), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   SC(134), %xmm2
    subsd   SC(124), %xmm2
    mulsd   SC(91), %xmm2
    addsd   %xmm2, %xmm0
    divsd   SC(90), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.use_FL:
    movsd   SC(80), %xmm0
    movsd   %xmm0, SC(60)
    movsd   SC(81), %xmm0
    movsd   %xmm0, SC(61)
    movsd   SC(82), %xmm0
    movsd   %xmm0, SC(62)
    movsd   SC(83), %xmm0
    movsd   %xmm0, SC(63)
    movsd   SC(84), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.use_FR:
    movsd   SC(110), %xmm0
    movsd   %xmm0, SC(60)
    movsd   SC(111), %xmm0
    movsd   %xmm0, SC(61)
    movsd   SC(112), %xmm0
    movsd   %xmm0, SC(62)
    movsd   SC(113), %xmm0
    movsd   %xmm0, SC(63)
    movsd   SC(114), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.std_branch:
    xorpd   %xmm0, %xmm0
    movsd   SC(72), %xmm1
    comisd  %xmm0, %xmm1
    jb      .std_hllc
    movsd   SC(80), %xmm0
    movsd   %xmm0, SC(60)
    movsd   SC(81), %xmm0
    movsd   %xmm0, SC(61)
    movsd   SC(82), %xmm0
    movsd   %xmm0, SC(62)
    movsd   SC(83), %xmm0
    movsd   %xmm0, SC(63)
    movsd   SC(84), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.std_hllc:
    /* qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) /
            (rho_R*(SR-u_R) - rho_L*(SL-u_L)) */
    movsd   RHO(%r9), %xmm0
    movsd   U(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   SC(73), %xmm2
    movsd   U(%r9), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1             /* rho_R*u_R*(SR-u_R) */

    movsd   RHO(%r8), %xmm2
    movsd   U(%r8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   SC(72), %xmm4
    movsd   U(%r8), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm3             /* rho_L*u_L*(SL-u_L) */

    subsd   %xmm3, %xmm1
    addsd   P(%r8), %xmm1
    subsd   P(%r9), %xmm1            /* numerator */

    movsd   RHO(%r9), %xmm2
    movsd   SC(73), %xmm3
    movsd   U(%r9), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm2             /* rho_R*(SR-u_R) */

    movsd   RHO(%r8), %xmm3
    movsd   SC(72), %xmm4
    movsd   U(%r8), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm3             /* rho_L*(SL-u_L) */

    subsd   %xmm3, %xmm2             /* denom */
    divsd   %xmm2, %xmm1
    movsd   %xmm1, SC(76)            /* qs */

    movsd   RHO(%r8), %xmm0
    movsd   SC(72), %xmm1
    movsd   U(%r8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   SC(76), %xmm1
    movsd   U(%r8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    addsd   P(%r8), %xmm0
    movsd   %xmm0, SC(77)            /* ps */

    xorpd   %xmm0, %xmm0
    movsd   SC(76), %xmm1
    comisd  %xmm0, %xmm1
    jb      .hllc_chkR

    /* K = L, S = SL */
    mov     %r8, %r11
    movsd   SC(72), %xmm0
    movsd   %xmm0, SC(78)             /* S */
    movsd   SC(74), %xmm0
    movsd   %xmm0, SC(79)             /* E_K */
    movsd   SC(80), %xmm0
    movsd   %xmm0, SC(140)
    movsd   SC(81), %xmm0
    movsd   %xmm0, SC(141)
    movsd   SC(82), %xmm0
    movsd   %xmm0, SC(142)
    movsd   SC(83), %xmm0
    movsd   %xmm0, SC(143)
    movsd   SC(84), %xmm0
    movsd   %xmm0, SC(144)
    movsd   SC(120), %xmm0
    movsd   %xmm0, SC(150)
    movsd   SC(121), %xmm0
    movsd   %xmm0, SC(151)
    movsd   SC(122), %xmm0
    movsd   %xmm0, SC(152)
    movsd   SC(123), %xmm0
    movsd   %xmm0, SC(153)
    movsd   SC(124), %xmm0
    movsd   %xmm0, SC(154)
    jmp     .hllc_compute

.hllc_chkR:
    xorpd   %xmm0, %xmm0
    movsd   SC(73), %xmm1
    comisd  %xmm0, %xmm1
    jae     .hllc_useR
    movsd   SC(110), %xmm0
    movsd   %xmm0, SC(60)
    movsd   SC(111), %xmm0
    movsd   %xmm0, SC(61)
    movsd   SC(112), %xmm0
    movsd   %xmm0, SC(62)
    movsd   SC(113), %xmm0
    movsd   %xmm0, SC(63)
    movsd   SC(114), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.hllc_useR:
    mov     %r9, %r11
    movsd   SC(73), %xmm0
    movsd   %xmm0, SC(78)
    movsd   SC(75), %xmm0
    movsd   %xmm0, SC(79)
    movsd   SC(110), %xmm0
    movsd   %xmm0, SC(140)
    movsd   SC(111), %xmm0
    movsd   %xmm0, SC(141)
    movsd   SC(112), %xmm0
    movsd   %xmm0, SC(142)
    movsd   SC(113), %xmm0
    movsd   %xmm0, SC(143)
    movsd   SC(114), %xmm0
    movsd   %xmm0, SC(144)
    movsd   SC(130), %xmm0
    movsd   %xmm0, SC(150)
    movsd   SC(131), %xmm0
    movsd   %xmm0, SC(151)
    movsd   SC(132), %xmm0
    movsd   %xmm0, SC(152)
    movsd   SC(133), %xmm0
    movsd   %xmm0, SC(153)
    movsd   SC(134), %xmm0
    movsd   %xmm0, SC(154)

.hllc_compute:
    /* r11 = K ptr; SC(78)=S; SC(79)=E_K; SC(76)=qs; SC(77)=ps
       SC(140..144)=F_K; SC(150..154)=U_K */
    movsd   SC(78), %xmm0
    movsd   SC(76), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, SC(85)              /* d = S - qs */

    movsd   SC(78), %xmm0
    movsd   U(%r11), %xmm1
    subsd   %xmm1, %xmm0               /* S - u_K */
    divsd   SC(85), %xmm0
    movsd   %xmm0, SC(87)              /* factor */

    movsd   RHO(%r11), %xmm0
    mulsd   SC(87), %xmm0
    movsd   %xmm0, SC(88)              /* Us0 */

    movsd   SC(88), %xmm0
    mulsd   SC(76), %xmm0
    movsd   %xmm0, SC(89)              /* Us1 */

    movsd   RHO(%r11), %xmm0
    mulsd   V(%r11), %xmm0
    mulsd   SC(87), %xmm0
    movsd   %xmm0, SC(160)              /* Us2 */

    movsd   RHO(%r11), %xmm0
    mulsd   W(%r11), %xmm0
    mulsd   SC(87), %xmm0
    movsd   %xmm0, SC(161)              /* Us3 */

    movsd   SC(79), %xmm0
    mulsd   SC(87), %xmm0               /* E_K*factor */
    movsd   SC(77), %xmm1
    mulsd   SC(76), %xmm1               /* ps*qs */
    movsd   P(%r11), %xmm2
    mulsd   U(%r11), %xmm2              /* p_K*u_K */
    subsd   %xmm2, %xmm1
    divsd   SC(85), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, SC(162)              /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    movsd   SC(88), %xmm0
    subsd   SC(150), %xmm0
    mulsd   SC(78), %xmm0
    addsd   SC(140), %xmm0
    movsd   %xmm0, SC(60)

    movsd   SC(89), %xmm0
    subsd   SC(151), %xmm0
    mulsd   SC(78), %xmm0
    addsd   SC(141), %xmm0
    movsd   %xmm0, SC(61)

    movsd   SC(160), %xmm0
    subsd   SC(152), %xmm0
    mulsd   SC(78), %xmm0
    addsd   SC(142), %xmm0
    movsd   %xmm0, SC(62)

    movsd   SC(161), %xmm0
    subsd   SC(153), %xmm0
    mulsd   SC(78), %xmm0
    addsd   SC(143), %xmm0
    movsd   %xmm0, SC(63)

    movsd   SC(162), %xmm0
    subsd   SC(154), %xmm0
    mulsd   SC(78), %xmm0
    addsd   SC(144), %xmm0
    movsd   %xmm0, SC(64)
    jmp     .riemann_finish

.riemann_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, SC(60)
    movsd   %xmm0, SC(61)
    movsd   %xmm0, SC(62)
    movsd   %xmm0, SC(63)
    movsd   %xmm0, SC(64)

.riemann_finish:
    /* ===== Step 4: artificial viscosity using q[f-1], q[f] ===== */
    mov     FR_Q(%rbp), %r12
    mov     %r15, %rax
    dec     %rax
    add     $4, %rax
    imul    $56, %rax, %rax
    add     %r12, %rax              /* A ptr */
    mov     %rax, %r13

    mov     FR_Q(%rbp), %r12
    mov     %r15, %rax
    add     $4, %rax
    imul    $56, %rax, %rax
    add     %r12, %rax              /* B ptr */
    mov     %rax, %r14

    movsd   U(%r14), %xmm0
    movsd   U(%r13), %xmm1
    subsd   %xmm0, %xmm1              /* u_A - u_B */
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   FR_CVISC(%rbp), %xmm1
    movsd   %xmm1, SC(100)            /* nu */

    /* C_A */
    movsd   RHO(%r13), %xmm0
    movsd   %xmm0, SC(101)
    movsd   U(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(102)
    movsd   V(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(103)
    movsd   W(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(104)
    movsd   U(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   V(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   W(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   RE(%r13), %xmm1
    movsd   %xmm1, SC(105)

    /* C_B */
    movsd   RHO(%r14), %xmm0
    movsd   %xmm0, SC(106)
    movsd   U(%r14), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(107)
    movsd   V(%r14), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(108)
    movsd   W(%r14), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, SC(109)
    movsd   U(%r14), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   V(%r14), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   W(%r14), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   RE(%r14), %xmm1
    movsd   %xmm1, SC(115)

    movsd   SC(100), %xmm9            /* nu */

    movsd   SC(101), %xmm0
    subsd   SC(106), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   SC(60), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(60)

    movsd   SC(102), %xmm0
    subsd   SC(107), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   SC(61), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(61)

    movsd   SC(103), %xmm0
    subsd   SC(108), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   SC(62), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(62)

    movsd   SC(104), %xmm0
    subsd   SC(109), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   SC(63), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(63)

    movsd   SC(105), %xmm0
    movsd   SC(115), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   SC(64), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, SC(64)

    /* store to flux[f] */
    mov     FR_FLUX(%rbp), %rax
    mov     %r15, %rcx
    imul    $40, %rcx, %rcx
    add     %rax, %rcx
    movsd   SC(60), %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   SC(61), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   SC(62), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   SC(63), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   SC(64), %xmm0
    movsd   %xmm0, 32(%rcx)

    inc     %r15
    jmp     .riemann_loop
.riemann_all_done:

    mov     FR_SAVERSP(%rbp), %r11
    mov     %r11, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:  .quad 0x8000000000000000, 0x8000000000000000
    .align 8
.Lone:       .double 1.0
.Ltwo:       .double 2.0
.Lthree:     .double 3.0
.Lfour:      .double 4.0
.Lfive:      .double 5.0
.Lseven:     .double 7.0
.Leleven:    .double 11.0
.Lsixth:     .double 0.16666666666666666
.Lquarter:   .double 0.25
.L13_12:     .double 1.0833333333333333
.Leps36:     .double 1e-36
.Ltiny99:    .double 1e-99
.Lp85:       .double 0.85
.Lp75:       .double 0.75
.Linv10:     .double 10.0
.Linv2:      .double 2.0
.Lp1:        .double 0.1
.Lp6:        .double 0.6
.Lp3:        .double 0.3
.Lhalf:      .double 0.5
