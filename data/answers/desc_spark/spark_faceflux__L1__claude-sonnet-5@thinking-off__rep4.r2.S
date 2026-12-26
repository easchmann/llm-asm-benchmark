/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * SysV x86-64. Scalar implementation using SSE2.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

#define OFF_N        -8
#define OFF_Q        -16
#define OFF_SHOCK    -24
#define OFF_HYBRID   -32
#define OFF_TINY     -40
#define OFF_SMALLDENS -48
#define OFF_SMALLPRES -56
#define OFF_CVISC    -64
#define OFF_FLUX     -72
#define OFF_FLATPTR  -80
#define OFF_RIGHTPTR -88
#define OFF_LEFTPTR  -96
#define OFF_CVAR     -104
#define OFF_FVAR     -112
#define OFF_NCELLS   -120
#define OFF_TMP1     -128
#define OFF_TMP2     -136
#define OFF_TMP3     -144
#define OFF_TMP4     -152
#define OFF_TMP5     -160
#define OFF_TMP6     -168
#define OFF_TMP7     -176
#define OFF_TMP8     -184
#define FRAME_FIXED_SIZE 400

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sub     $FRAME_FIXED_SIZE, %rsp

    mov     %rdi, OFF_N(%rbp)
    mov     %rsi, OFF_Q(%rbp)
    mov     %rdx, OFF_SHOCK(%rbp)
    mov     %rcx, OFF_HYBRID(%rbp)
    movsd   %xmm0, OFF_TINY(%rbp)
    movsd   %xmm1, OFF_SMALLDENS(%rbp)
    movsd   %xmm2, OFF_SMALLPRES(%rbp)
    movsd   %xmm3, OFF_CVISC(%rbp)
    mov     %r8, OFF_FLUX(%rbp)

    /* n_cells = n + 2  (cells -1..n inclusive) */
    mov     OFF_N(%rbp), %rax
    add     $2, %rax
    mov     %rax, OFF_NCELLS(%rbp)

    mov     %rax, %rcx
    imul    $15, %rcx, %rcx
    imul    $8, %rcx, %rcx
    add     $31, %rcx
    and     $-16, %rcx
    sub     %rcx, %rsp
    mov     %rsp, %r9

    mov     %r9, OFF_FLATPTR(%rbp)
    mov     OFF_NCELLS(%rbp), %rax
    lea     (%r9, %rax, 8), %r10
    mov     %r10, OFF_RIGHTPTR(%rbp)
    mov     OFF_NCELLS(%rbp), %rax
    imul    $56, %rax, %rax
    add     %r10, %rax
    mov     %rax, OFF_LEFTPTR(%rbp)

    /* ============ STEP 1: compute flat[c] for c = -1 .. n ============ */
    mov     $-1, %rax
    mov     %rax, OFF_CVAR(%rbp)
flat_loop:
    mov     OFF_CVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      flat_loop_end

    movsd   .Lone(%rip), %xmm15

    mov     %rax, %r8
    dec     %r8
    mov     $0, %r11
flat_j_loop:
    mov     OFF_Q(%rbp), %r12
    lea     4(%r8), %r13
    imul    $56, %r13, %r14
    add     %r14, %r12

    mov     %r12, %r13
    add     $56, %r13
    movsd   32(%r13), %xmm0
    mov     %r12, %r14
    sub     $56, %r14
    movsd   32(%r14), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, OFF_TMP1(%rbp)

    mov     %r12, %r13
    add     $112, %r13
    movsd   32(%r13), %xmm0
    mov     %r12, %r14
    sub     $112, %r14
    movsd   32(%r14), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, OFF_TMP2(%rbp)

    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   .Ltinyflat(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   OFF_TMP1(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP3(%rbp)

    movsd   40(%r12), %xmm1
    movsd   32(%r12), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   OFF_TMP1(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP4(%rbp)

    movsd   .Lp85(%rip), %xmm0
    subsd   OFF_TMP3(%rbp), %xmm0
    movsd   .Linv10(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)

    mov     %r12, %r13
    add     $56, %r13
    movsd   8(%r13), %xmm0
    mov     %r12, %r14
    sub     $56, %r14
    movsd   8(%r14), %xmm1
    comisd  %xmm1, %xmm0
    jae     flat_skip_second

    movsd   .Lp75(%rip), %xmm0
    subsd   OFF_TMP4(%rbp), %xmm0
    movsd   .Linv50(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   OFF_TMP5(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)
    jmp     flat_after_g2
flat_skip_second:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)
flat_after_g2:

    movsd   OFF_TMP5(%rbp), %xmm0
    minsd   %xmm0, %xmm15

    inc     %r8
    inc     %r11
    cmp     $3, %r11
    jl      flat_j_loop

    mov     OFF_FLATPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx
    lea     (%r9, %rcx, 8), %r10
    movsd   %xmm15, (%r10)

    mov     OFF_CVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_CVAR(%rbp)
    jmp     flat_loop
flat_loop_end:

    /* ============ STEP 2: compute right[c], left[c] for c=-1..n ============ */
    mov     $-1, %rax
    mov     %rax, OFF_CVAR(%rbp)
face_loop:
    mov     OFF_CVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      face_loop_end

    mov     OFF_FLATPTR(%rbp), %r9
    lea     1(%rax), %rcx
    lea     (%r9, %rcx, 8), %r10
    movsd   (%r10), %xmm14

    mov     OFF_Q(%rbp), %r12
    lea     4(%rax), %r13
    imul    $56, %r13, %r14
    add     %r14, %r12

    mov     $0, %r11
k_loop:
    mov     %r12, %r13
    sub     $112, %r13
    movsd   (%r13,%r11,8), %xmm0
    mov     %r12, %r13
    sub     $56, %r13
    movsd   (%r13,%r11,8), %xmm1
    movsd   (%r12,%r11,8), %xmm2
    mov     %r12, %r13
    add     $56, %r13
    movsd   (%r13,%r11,8), %xmm3
    mov     %r12, %r13
    add     $112, %r13
    movsd   (%r13,%r11,8), %xmm4

    movsd   %xmm0, OFF_TMP1(%rbp)
    movsd   %xmm1, OFF_TMP2(%rbp)
    movsd   %xmm2, OFF_TMP3(%rbp)
    movsd   %xmm3, OFF_TMP4(%rbp)
    movsd   %xmm4, OFF_TMP5(%rbp)

    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    movsd   .Lthree(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, OFF_TMP6(%rbp)

    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, OFF_TMP7(%rbp)

    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5

    movsd   %xmm2, %xmm6
    movsd   .Lthree(%rip), %xmm8
    mulsd   %xmm8, %xmm6
    movsd   %xmm3, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, OFF_TMP8(%rbp)

    movsd   OFF_TMP6(%rbp), %xmm0
    movsd   OFF_TMP8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0

    movsd   .Leps36(%rip), %xmm9
    movsd   OFF_TMP6(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP6(%rbp)

    movsd   OFF_TMP7(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP7(%rbp)

    movsd   OFF_TMP8(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP8(%rbp)

    movsd   .Ld1r(%rip), %xmm0
    mulsd   OFF_TMP6(%rbp), %xmm0
    movsd   .Ld2r(%rip), %xmm1
    mulsd   OFF_TMP7(%rbp), %xmm1
    movsd   .Ld3r(%rip), %xmm2
    mulsd   OFF_TMP8(%rbp), %xmm2

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6

    movsd   OFF_TMP1(%rbp), %xmm0
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm0
    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   .Lseven(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_TMP3(%rbp), %xmm1
    movsd   .Leleven(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm0
    mulsd   %xmm4, %xmm0

    movsd   OFF_TMP2(%rbp), %xmm1
    xorpd   .Lsignmask(%rip), %xmm1
    movsd   OFF_TMP3(%rbp), %xmm2
    movsd   .Lfive(%rip), %xmm7
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   OFF_TMP4(%rbp), %xmm2
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0

    movsd   OFF_TMP3(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    movsd   OFF_TMP4(%rbp), %xmm2
    movsd   .Lfive(%rip), %xmm7
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    movsd   OFF_TMP5(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP6(%rbp)

    movsd   OFF_TMP1(%rbp), %xmm0
    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   OFF_TMP3(%rbp), %xmm2
    movsd   OFF_TMP4(%rbp), %xmm3
    movsd   OFF_TMP5(%rbp), %xmm4

    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm0, %xmm9
    movsd   %xmm1, %xmm10
    movsd   .Lfour(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lthree(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5
    movsd   %xmm5, OFF_TMP7(%rbp)

    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5
    movsd   %xmm5, OFF_TMP8(%rbp)

    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm2, %xmm9
    movsd   .Lthree(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lfour(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5

    movsd   OFF_TMP7(%rbp), %xmm0
    subsd   %xmm5, %xmm0
    andpd   .Labsmask(%rip), %xmm0

    movsd   .Leps36(%rip), %xmm9
    movsd   OFF_TMP7(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP7(%rbp)

    movsd   OFF_TMP8(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP8(%rbp)

    movsd   %xmm5, %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2

    movsd   .Ld1l(%rip), %xmm0
    mulsd   OFF_TMP7(%rbp), %xmm0
    movsd   .Ld2l(%rip), %xmm1
    mulsd   OFF_TMP8(%rbp), %xmm1
    movsd   .Ld3l(%rip), %xmm3
    mulsd   %xmm2, %xmm3

    movsd   %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm3, %xmm7
    divsd   %xmm4, %xmm7

    movsd   OFF_TMP1(%rbp), %xmm0
    xorpd   .Lsignmask(%rip), %xmm0
    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   .Lfive(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    movsd   OFF_TMP3(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm0
    mulsd   %xmm5, %xmm0

    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    movsd   OFF_TMP3(%rbp), %xmm2
    movsd   .Lfive(%rip), %xmm8
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm1
    movsd   OFF_TMP4(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0

    movsd   OFF_TMP3(%rbp), %xmm1
    movsd   .Leleven(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    movsd   OFF_TMP4(%rbp), %xmm2
    movsd   .Lseven(%rip), %xmm8
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm1
    movsd   OFF_TMP5(%rbp), %xmm2
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0

    movsd   OFF_TMP6(%rbp), %xmm1
    movsd   OFF_TMP3(%rbp), %xmm2

    movsd   %xmm14, %xmm3
    movsd   %xmm1, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm3, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4

    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    movsd   %xmm4, %xmm8
    subsd   %xmm2, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm8
    ja      k_store
    movsd   %xmm2, %xmm4
    movsd   %xmm2, %xmm6
k_store:
    mov     OFF_RIGHTPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r10
    movsd   %xmm4, (%r10,%r11,8)

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     (%r9, %rcx), %r10
    movsd   %xmm6, (%r10,%r11,8)

    inc     %r11
    cmp     $7, %r11
    jl      k_loop

    mov     OFF_RIGHTPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r10
    movsd   (%r10), %xmm0
    movsd   OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    movsd   OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     (%r9, %rcx), %r10
    movsd   (%r10), %xmm0
    movsd   OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    movsd   OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    mov     OFF_CVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_CVAR(%rbp)
    jmp     face_loop
face_loop_end:

    /* ============ STEP 3 & 4: Riemann flux + artificial viscosity ============ */
    mov     $0, %rax
    mov     %rax, OFF_FVAR(%rbp)
riemann_loop:
    mov     OFF_FVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      riemann_loop_end

    mov     OFF_RIGHTPTR(%rbp), %r9
    lea     0(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r12

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     1(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r13

    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   16(%r12), %xmm2
    movsd   24(%r12), %xmm3
    movsd   32(%r12), %xmm4
    movsd   40(%r12), %xmm5

    movsd   (%r13), %xmm6
    movsd   8(%r13), %xmm7
    movsd   16(%r13), %xmm8
    movsd   24(%r13), %xmm9
    movsd   32(%r13), %xmm10
    movsd   40(%r13), %xmm11

    movsd   %xmm0, OFF_TMP1(%rbp)
    movsd   %xmm1, OFF_TMP2(%rbp)
    movsd   %xmm4, OFF_TMP3(%rbp)
    movsd   %xmm6, OFF_TMP4(%rbp)
    movsd   %xmm7, OFF_TMP5(%rbp)
    movsd   %xmm10, OFF_TMP6(%rbp)

    mov     $0, %r8
    movsd   OFF_TINY(%rbp), %xmm12

    movsd   %xmm0, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check2
    comisd  %xmm12, %xmm13
    jae     check2
    mov     $1, %r8
check2:
    movsd   %xmm6, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check3
    comisd  %xmm12, %xmm13
    jae     check3
    mov     $1, %r8
check3:
    movsd   %xmm4, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check4
    comisd  %xmm12, %xmm13
    jae     check4
    mov     $1, %r8
check4:
    movsd   %xmm10, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     checkdone
    comisd  %xmm12, %xmm13
    jae     checkdone
    mov     $1, %r8
checkdone:

    mov     OFF_FLUX(%rbp), %r14
    mov     OFF_FVAR(%rbp), %rax
    imul    $40, %rax, %rax
    add     %rax, %r14

    cmp     $1, %r8
    jne     do_full_riemann

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     riemann_visc

do_full_riemann:
    movsd   40(%r12), %xmm0
    movsd   32(%r12), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r12), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_TMP7(%rbp)

    movsd   40(%r13), %xmm0
    movsd   32(%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_TMP8(%rbp)

    movsd   8(%r12), %xmm0
    subsd   OFF_TMP7(%rbp), %xmm0
    movsd   8(%r13), %xmm1
    subsd   OFF_TMP8(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP1(%rbp)

    movsd   8(%r12), %xmm0
    addsd   OFF_TMP7(%rbp), %xmm0
    movsd   8(%r13), %xmm1
    addsd   OFF_TMP8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP2(%rbp)

    movsd   8(%r12), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r12), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%r12), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP3(%rbp)

    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%r13), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP4(%rbp)

    mov     OFF_HYBRID(%rbp), %rcx
    cmp     $0, %rcx
    je      not_hybrid_case
    mov     OFF_SHOCK(%rbp), %rdx
    mov     OFF_FVAR(%rbp), %rax
    mov     (%rdx,%rax,8), %rsi
    lea     1(%rax), %rdi
    mov     (%rdx,%rdi,8), %rdi
    or      %rdi, %rsi
    cmp     $0, %rsi
    jne     hybrid_branch
not_hybrid_case:
    jmp     non_hybrid_branch

hybrid_branch:
    movsd   OFF_TMP1(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      use_FL
    movsd   OFF_TMP2(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      use_FR
    jmp     use_HLL

use_FL:
    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   16(%r12), %xmm2
    movsd   24(%r12), %xmm3
    movsd   32(%r12), %xmm4
    movsd   OFF_TMP3(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 8(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%r14)

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

use_FR:
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4
    movsd   OFF_TMP4(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 8(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%r14)

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

use_HLL:
    movsd   OFF_TMP1(%rbp), %xmm15
    movsd   OFF_TMP2(%rbp), %xmm14

    mov     $0, %r15
hll_comp_loop:
    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   16(%r12), %xmm2
    movsd   24(%r12), %xmm3
    movsd   32(%r12), %xmm4
    movsd   OFF_TMP3(%rbp), %xmm5

    movsd   (%r13), %xmm6
    movsd   8(%r13), %xmm7
    movsd   16(%r13), %xmm8
    movsd   24(%r13), %xmm9
    movsd   32(%r13), %xmm10
    movsd   OFF_TMP4(%rbp), %xmm11

    cmp     $0, %r15
    jne     hll_c1
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    jmp     hll_combine
hll_c1:
    cmp     $1, %r15
    jne     hll_c2
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm4, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm10, %xmm13
    mulsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm6
    jmp     hll_combine
hll_c2:
    cmp     $2, %r15
    jne     hll_c3
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm2, %xmm0
    mulsd   %xmm8, %xmm6
    jmp     hll_combine
hll_c3:
    cmp     $3, %r15
    jne     hll_c4
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm9, %xmm13
    mulsd   %xmm3, %xmm0
    mulsd   %xmm9, %xmm6
    jmp     hll_combine
hll_c4:
    movsd   %xmm5, %xmm12
    addsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm11, %xmm13
    addsd   %xmm10, %xmm13
    mulsd   %xmm7, %xmm13
    movsd   %xmm5, %xmm0
    movsd   %xmm11, %xmm6

hll_combine:
    movsd   %xmm14, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   %xmm15, %xmm2
    mulsd   %xmm13, %xmm2
    subsd   %xmm2, %xmm1

    movsd   %xmm6, %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm14, %xmm4
    mulsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm1

    movsd   %xmm14, %xmm5
    subsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm1

    mov     %r15, %rax
    imul    $8, %rax, %rax
    movsd   %xmm1, (%r14,%rax)

    inc     %r15
    cmp     $5, %r15
    jl      hll_comp_loop
    jmp     riemann_visc

non_hybrid_branch:
    movsd   OFF_TMP1(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     use_FL

    movsd   OFF_TMP2(%rbp), %xmm10
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm10, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3

    movsd   OFF_TMP1(%rbp), %xmm11
    movsd   (%r12), %xmm4
    movsd   8(%r12), %xmm5
    movsd   %xmm11, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm7

    subsd   %xmm7, %xmm3
    movsd   32(%r12), %xmm8
    addsd   %xmm8, %xmm3
    movsd   32(%r13), %xmm9
    subsd   %xmm9, %xmm3

    movsd   %xmm0, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm4, %xmm13
    mulsd   %xmm6, %xmm13
    subsd   %xmm13, %xmm12

    movsd   %xmm3, %xmm14
    divsd   %xmm12, %xmm14
    movsd   %xmm14, OFF_TMP7(%rbp)

    movsd   %xmm14, %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm4, %xmm1
    mulsd   %xmm6, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    movsd   %xmm1, OFF_TMP8(%rbp)

    movsd   OFF_TMP7(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     star_use_L

    movsd   OFF_TMP2(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     star_use_R
    jmp     use_FR

star_use_L:
    movsd   OFF_TMP1(%rbp), %xmm6
    jmp     star_compute

star_use_R:
    movsd   OFF_TMP2(%rbp), %xmm6

star_compute:
    movsd   OFF_TMP7(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jae     star_reload_L
star_reload_R:
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4
    movsd   OFF_TMP4(%rbp), %xmm5
    movsd   OFF_TMP2(%rbp), %xmm6
    jmp     star_reload_done
star_reload_L:
    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   16(%r12), %xmm2
    movsd   24(%r12), %xmm3
    movsd   32(%r12), %xmm4
    movsd   OFF_TMP3(%rbp), %xmm5
    movsd   OFF_TMP1(%rbp), %xmm6
star_reload_done:
    movsd   %xmm6, %xmm7
    subsd   OFF_TMP7(%rbp), %xmm7
    movsd   %xmm7, OFF_TMP5(%rbp)

    movsd   %xmm6, %xmm8
    subsd   %xmm1, %xmm8

    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9
    movsd   %xmm9, OFF_TMP6(%rbp)

    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   OFF_TMP6(%rbp), %xmm9
    movsd   %xmm9, %xmm10
    subsd   %xmm0, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, (%r14)

    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   OFF_TMP6(%rbp), %xmm9
    mulsd   OFF_TMP7(%rbp), %xmm9
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 8(%r14)

    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   OFF_TMP6(%rbp), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 16(%r14)

    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   OFF_TMP6(%rbp), %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 24(%r14)

    movsd   %xmm6, OFF_TMP2(%rbp)
    movsd   OFF_TMP2(%rbp), %xmm9
    subsd   %xmm1, %xmm9
    movsd   OFF_TMP5(%rbp), %xmm11
    movsd   %xmm5, %xmm12
    mulsd   %xmm9, %xmm12
    divsd   %xmm11, %xmm12
    movsd   OFF_TMP8(%rbp), %xmm13
    mulsd   OFF_TMP7(%rbp), %xmm13
    movsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    subsd   %xmm9, %xmm13
    divsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12

    movsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm12, %xmm8
    subsd   %xmm5, %xmm8
    mulsd   OFF_TMP2(%rbp), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

riemann_visc:
    mov     OFF_Q(%rbp), %r12
    mov     OFF_FVAR(%rbp), %rax
    lea     3(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r12,%rcx), %r13
    lea     4(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r12,%rcx), %r15

    movsd   8(%r13), %xmm0
    movsd   8(%r15), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    xorpd   .Lsignmask(%rip), %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   OFF_CVISC(%rbp), %xmm4
    mulsd   %xmm4, %xmm2

    movsd   (%r13), %xmm5
    movsd   8(%r13), %xmm6
    movsd   16(%r13), %xmm7
    movsd   24(%r13), %xmm8
    movsd   48(%r13), %xmm9

    movsd   %xmm5, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm5, %xmm12
    mulsd   %xmm8, %xmm12

    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lhalf(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    mulsd   %xmm5, %xmm13
    addsd   %xmm9, %xmm13

    movsd   (%r15), %xmm0
    movsd   8(%r15), %xmm1
    movsd   16(%r15), %xmm3
    movsd   24(%r15), %xmm4
    movsd   48(%r15), %xmm5

    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm4, %xmm9

    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm14
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    addsd   %xmm5, %xmm14

    movsd   (%r13), %xmm15
    subsd   %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   (%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, (%r14)

    movsd   %xmm10, %xmm15
    subsd   %xmm7, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   8(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 8(%r14)

    movsd   %xmm11, %xmm15
    subsd   %xmm8, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   16(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 16(%r14)

    movsd   %xmm12, %xmm15
    subsd   %xmm9, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   24(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 24(%r14)

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   32(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r14)

    mov     OFF_FVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_FVAR(%rbp)
    jmp     riemann_loop
riemann_loop_end:

    mov     %rbp, %rsp
    sub     $40, %rsp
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
.Lone:        .double 1.0
.Lhalf:       .double 0.5
.Ltwo:        .double 2.0
.Lthree:      .double 3.0
.Lfour:       .double 4.0
.Lfive:       .double 5.0
.Lseven:      .double 7.0
.Leleven:     .double 11.0
.Lsixth:      .double 0.16666666666666666
.L13_12:      .double 1.0833333333333333
.Lquarter:    .double 0.25
.Leps36:      .double 1e-36
.Ltinyflat:   .double 1e-99
.Lp85:        .double 0.85
.Lp75:        .double 0.75
.Linv10:      .double 10.0
.Linv50:      .double 2.0
.Ld1r:        .double 0.1
.Ld2r:        .double 0.6
.Ld3r:        .double 0.3
.Ld1l:        .double 0.3
.Ld2l:        .double 0.6
.Ld3l:        .double 0.1
    .align 16
.Labsmask:    .quad 0x7fffffffffffffff
              .quad 0x7fffffffffffffff
    .align 16
.Lsignmask:   .quad 0x8000000000000000
              .quad 0x8000000000000000
