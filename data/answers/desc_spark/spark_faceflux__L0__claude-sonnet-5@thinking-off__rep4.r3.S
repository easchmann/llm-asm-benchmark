/* spark_faceflux.S
 * x86-64 GNU as, AT&T syntax, SysV ABI, SSE2 scalar doubles.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .equ G, 4

/* Stack layout (relative to rbp, after push rbp; mov rsp,rbp; sub $FRAME,rsp):
 * We keep a single big frame for the whole function (no sub-calls change rbp).
 * Args:
 *  -8   : n
 *  -16  : q
 *  -24  : shock
 *  -32  : hybrid
 *  -40  : flux
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 * loop var:
 *  -80  : c
 * prevp/qm/qp (7 doubles each = 56 bytes):
 *  -200 .. -144  : prevp   (-200 base)
 *  -300 .. -244  : qm      (-300 base)
 *  -400 .. -344  : qp      (-400 base)
 * scratch for flattening / reconstruct / riemann : -3000 .. -600
 */
    .equ FRAME, 3200

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME, %rsp
    and     $-32, %rsp

    mov     %rdi, -8(%rbp)
    mov     %rsi, -16(%rbp)
    mov     %rdx, -24(%rbp)
    mov     %rcx, -32(%rbp)
    mov     %r8, -40(%rbp)
    movsd   %xmm0, -48(%rbp)
    movsd   %xmm1, -56(%rbp)
    movsd   %xmm2, -64(%rbp)
    movsd   %xmm3, -72(%rbp)

    movq    $-1, -80(%rbp)

.Lc_loop:
    mov     -80(%rbp), %rax
    cmp     -8(%rbp), %rax
    jg      .Lc_loop_end

    mov     %rax, %r12
    call    flattening_fn
    movsd   %xmm0, -600(%rbp)

    mov     %r12, %rax
    movsd   -600(%rbp), %xmm0
    lea     -300(%rbp), %r10
    lea     -400(%rbp), %r11
    call    reconstruct_fn

    cmp     $0, %r12
    jl      .Lskip_flux

    mov     -16(%rbp), %rbx
    mov     %r12, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    lea     (%rbx, %rax, 8), %r13

    mov     %r12, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    lea     (%rbx, %rax, 8), %r14

    mov     -40(%rbp), %rbx
    mov     %r12, %rax
    imul    $5, %rax, %rax
    lea     (%rbx, %rax, 8), %r15

    mov     -32(%rbp), %rax
    test    %rax, %rax
    jz      .Lhll_zero
    mov     -24(%rbp), %rdx
    mov     %r12, %rax
    movq    (%rdx, %rax, 8), %xmm0
    mov     %r12, %rax
    inc     %rax
    movq    (%rdx, %rax, 8), %xmm1
    movq    %xmm0, %rcx
    movq    %xmm1, %rsi
    or      %rsi, %rcx
    test    %rcx, %rcx
    jz      .Lhll_zero
    mov     $1, %ecx
    jmp     .Lhll_done
.Lhll_zero:
    xor     %ecx, %ecx
.Lhll_done:
    mov     %ecx, -608(%rbp)

    lea     -200(%rbp), %rdi
    lea     -300(%rbp), %rsi
    mov     -608(%rbp), %edx
    movsd   -48(%rbp), %xmm0
    mov     %r15, %rcx
    call    riemann_fn

    movsd   8(%r14), %xmm1
    movsd   8(%r13), %xmm2
    subsd   %xmm2, %xmm1
    xorpd   .Lsignmask(%rip), %xmm1
    movsd   %xmm1, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3
    movsd   -72(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -616(%rbp)

    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm1
    movsd   48(%r13), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -624(%rbp)

    movsd   (%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   16(%r14), %xmm2
    movsd   24(%r14), %xmm3
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm1
    movsd   48(%r14), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -632(%rbp)

    movsd   (%r13), %xmm0
    movsd   (%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   (%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15)

    movsd   (%r13), %xmm0
    mulsd   8(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   8(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   8(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r15)

    movsd   (%r13), %xmm0
    mulsd   16(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   16(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   16(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r15)

    movsd   (%r13), %xmm0
    mulsd   24(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   24(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   24(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r15)

    movsd   -624(%rbp), %xmm0
    movsd   -632(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   32(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r15)

.Lskip_flux:
    lea     -200(%rbp), %rdi
    lea     -400(%rbp), %rsi
    mov     $7, %ecx
.Lcopy_prevp:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %ecx
    jnz     .Lcopy_prevp

    mov     -80(%rbp), %rax
    inc     %rax
    mov     %rax, -80(%rbp)
    jmp     .Lc_loop

.Lc_loop_end:
    add     $FRAME, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

/* ============================================================
 * flattening_fn
 * Input: rax = i (cell index, signed long)
 * Output: xmm0 = flattening factor
 * Uses scratch -700 .. -790
 * ============================================================ */
flattening_fn:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, -700(%rbp)

    mov     %rax, %r8
    mov     %r8, %r10
    dec     %r10
    mov     %r8, %r11
    inc     %r11

.Lflat_loop:
    cmp     %r11, %r10
    jg      .Lflat_done

    mov     -16(%rbp), %rbx

    mov     %r10, %rax
    inc     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm1

    mov     %r10, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -710(%rbp)

    mov     %r10, %rax
    add     $2, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm1

    mov     %r10, %rax
    sub     $2, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -720(%rbp)

    movsd   -710(%rbp), %xmm0
    movsd   .Lfabsmask(%rip), %xmm3
    andpd   %xmm3, %xmm0
    movsd   %xmm0, -730(%rbp)

    movsd   -720(%rbp), %xmm0
    andpd   %xmm3, %xmm0
    movsd   %xmm0, -740(%rbp)

    movsd   -740(%rbp), %xmm0
    movsd   .Leps99(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -730(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -750(%rbp)

    mov     %r10, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $5, %rax
    movsd   (%rbx, %rax, 8), %xmm0
    mov     %r10, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -730(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -760(%rbp)

    movsd   .Lc085(%rip), %xmm0
    movsd   -750(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Linv01(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -770(%rbp)

    mov     %r10, %rax
    inc     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $1, %rax
    movsd   (%rbx, %rax, 8), %xmm0

    mov     %r10, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $1, %rax
    movsd   (%rbx, %rax, 8), %xmm1

    comisd  %xmm1, %xmm0
    jae     .Lflat_else

    movsd   .Lc075(%rip), %xmm0
    movsd   -760(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Linv05(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   -770(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -770(%rbp)
    jmp     .Lflat_minupdate

.Lflat_else:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, -770(%rbp)

.Lflat_minupdate:
    movsd   -700(%rbp), %xmm0
    movsd   -770(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -700(%rbp)

    inc     %r10
    jmp     .Lflat_loop

.Lflat_done:
    movsd   -700(%rbp), %xmm0
    ret

/* ============================================================
 * reconstruct_fn
 * Input: rax = i, xmm0 = f, r10 = qm ptr, r11 = qp ptr
 * Uses scratch -800 .. -995
 * ============================================================ */
reconstruct_fn:
    movsd   %xmm0, -800(%rbp)
    mov     %rax, -808(%rbp)
    mov     %r10, -816(%rbp)
    mov     %r11, -824(%rbp)

    xor     %r9, %r9
.Lrecon_vloop:
    cmp     $7, %r9
    jge     .Lrecon_done

    mov     -16(%rbp), %rbx
    mov     -808(%rbp), %rax

    mov     %rax, %rcx
    sub     $2, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -840(%rbp)

    mov     %rax, %rcx
    sub     $1, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -848(%rbp)

    mov     %rax, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -856(%rbp)

    mov     %rax, %rcx
    add     $1, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -864(%rbp)

    mov     %rax, %rcx
    add     $2, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -872(%rbp)

    movsd   -840(%rbp), %xmm0
    movsd   -848(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    movsd   -856(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -880(%rbp)

    movsd   -840(%rbp), %xmm0
    movsd   .Lfour(%rip), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm0
    movsd   .Lthree(%rip), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm0
    movsd   %xmm0, -888(%rbp)

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -896(%rbp)

    movsd   -848(%rbp), %xmm0
    movsd   -856(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    movsd   -864(%rbp), %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -880(%rbp)

    movsd   -848(%rbp), %xmm0
    subsd   %xmm3, %xmm0
    movsd   %xmm0, -888(%rbp)

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -904(%rbp)

    movsd   -856(%rbp), %xmm0
    movsd   -864(%rbp), %xmm1
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    movsd   -872(%rbp), %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -880(%rbp)

    movsd   .Lthree(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0
    movsd   .Lfour(%rip), %xmm4
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, -888(%rbp)

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -912(%rbp)

    movsd   -896(%rbp), %xmm0
    movsd   -912(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Lfabsmask(%rip), %xmm2
    andpd   %xmm2, %xmm0
    movsd   %xmm0, -920(%rbp)

    movsd   -896(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -896(%rbp)

    movsd   -904(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -904(%rbp)

    movsd   -912(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -912(%rbp)

    movsd   .Lp01(%rip), %xmm0
    mulsd   -896(%rbp), %xmm0
    movsd   %xmm0, -928(%rbp)
    movsd   .Lp06(%rip), %xmm0
    mulsd   -904(%rbp), %xmm0
    movsd   %xmm0, -936(%rbp)
    movsd   .Lp03(%rip), %xmm0
    mulsd   -912(%rbp), %xmm0
    movsd   %xmm0, -944(%rbp)

    movsd   -928(%rbp), %xmm0
    addsd   -936(%rbp), %xmm0
    addsd   -944(%rbp), %xmm0
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -952(%rbp)

    movsd   .Lc26(%rip), %xmm0
    mulsd   -840(%rbp), %xmm0
    movsd   .Cm76(%rip), %xmm1
    mulsd   -848(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc116(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -928(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -960(%rbp)

    movsd   .Cm16(%rip), %xmm0
    mulsd   -848(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -936(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -968(%rbp)

    movsd   .Lc26(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Cm16(%rip), %xmm1
    mulsd   -872(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -944(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -976(%rbp)

    movsd   -960(%rbp), %xmm0
    addsd   -968(%rbp), %xmm0
    addsd   -976(%rbp), %xmm0

    movsd   -800(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   -856(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -984(%rbp)

    movsd   .Lp03(%rip), %xmm0
    mulsd   -896(%rbp), %xmm0
    movsd   %xmm0, -928(%rbp)
    movsd   .Lp06(%rip), %xmm0
    mulsd   -904(%rbp), %xmm0
    movsd   %xmm0, -936(%rbp)
    movsd   .Lp01(%rip), %xmm0
    mulsd   -912(%rbp), %xmm0
    movsd   %xmm0, -944(%rbp)

    movsd   -928(%rbp), %xmm0
    addsd   -936(%rbp), %xmm0
    addsd   -944(%rbp), %xmm0
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -952(%rbp)

    movsd   .Cm16(%rip), %xmm0
    mulsd   -840(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -848(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -928(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -960(%rbp)

    movsd   .Lc26(%rip), %xmm0
    mulsd   -848(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Cm16(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -936(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -968(%rbp)

    movsd   .Lc116(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0
    movsd   .Cm76(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -872(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -944(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -976(%rbp)

    movsd   -960(%rbp), %xmm0
    addsd   -968(%rbp), %xmm0
    addsd   -976(%rbp), %xmm0

    movsd   -800(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   -856(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -992(%rbp)

    movsd   -984(%rbp), %xmm0
    movsd   -856(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -856(%rbp), %xmm2
    movsd   -992(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm0
    ja      .Lrecon_nosnap
    movsd   -856(%rbp), %xmm0
    movsd   %xmm0, -984(%rbp)
    movsd   %xmm0, -992(%rbp)
.Lrecon_nosnap:

    mov     -824(%rbp), %r11
    mov     -816(%rbp), %r10
    movsd   -984(%rbp), %xmm0
    movsd   %xmm0, (%r11, %r9, 8)
    movsd   -992(%rbp), %xmm0
    movsd   %xmm0, (%r10, %r9, 8)

    inc     %r9
    jmp     .Lrecon_vloop

.Lrecon_done:
    mov     -824(%rbp), %r11
    mov     -816(%rbp), %r10
    movsd   -56(%rbp), %xmm5
    movsd   -64(%rbp), %xmm6

    movsd   (%r11), %xmm0
    maxsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11)
    movsd   32(%r11), %xmm0
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, 32(%r11)

    movsd   (%r10), %xmm0
    maxsd   %xmm5, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, 32(%r10)

    ret

/* ============================================================
 * riemann_fn
 * Inputs: rdi = L ptr, rsi = R ptr, edx = hll flag, xmm0 = tiny, rcx = F ptr
 * Uses scratch -1000 .. -2000
 * ============================================================ */
riemann_fn:
    mov     %rdi, -1000(%rbp)
    mov     %rsi, -1008(%rbp)
    mov     %edx, -1016(%rbp)
    movsd   %xmm0, -1024(%rbp)
    mov     %rcx, -1032(%rbp)

    mov     -1000(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   32(%rax), %xmm2
    mov     -1008(%rbp), %rax
    movsd   (%rax), %xmm3
    movsd   8(%rax), %xmm4
    movsd   32(%rax), %xmm5

    movsd   %xmm0, -1040(%rbp)
    movsd   %xmm1, -1048(%rbp)
    movsd   %xmm2, -1056(%rbp)
    movsd   %xmm3, -1064(%rbp)
    movsd   %xmm4, -1072(%rbp)
    movsd   %xmm5, -1080(%rbp)

    xorpd   %xmm6, %xmm6
    movsd   -1024(%rbp), %xmm7

    movsd   -1040(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r8d

    movsd   -1064(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    movsd   -1056(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    movsd   -1080(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    test    %r8d, %r8d
    jz      .Lriemann_normal
    mov     -1032(%rbp), %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    ret

.Lriemann_normal:
    mov     -1000(%rbp), %rax
    movsd   40(%rax), %xmm0
    mulsd   -1056(%rbp), %xmm0
    movsd   -1040(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1088(%rbp)

    mov     -1008(%rbp), %rax
    movsd   40(%rax), %xmm0
    mulsd   -1080(%rbp), %xmm0
    movsd   -1064(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1096(%rbp)

    movsd   -1048(%rbp), %xmm0
    subsd   -1088(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    subsd   -1096(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, -1104(%rbp)

    movsd   -1048(%rbp), %xmm0
    addsd   -1088(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    addsd   -1096(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, -1112(%rbp)

    mov     -1000(%rbp), %rbx
    movsd   8(%rbx), %xmm0
    movsd   16(%rbx), %xmm1
    movsd   24(%rbx), %xmm2
    mulsd   %xmm0, %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -1120(%rbp)

    mov     -1008(%rbp), %rbx
    movsd   8(%rbx), %xmm0
    movsd   16(%rbx), %xmm1
    movsd   24(%rbx), %xmm2
    mulsd   %xmm0, %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -1128(%rbp)

    /* UL: -1200 dens, -1192 momx, -1184 momy, -1176 momz, -1168 energy */
    mov     -1000(%rbp), %rbx
    movsd   -1040(%rbp), %xmm0
    movsd   %xmm0, -1200(%rbp)
    movsd   8(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1192(%rbp)
    movsd   16(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1184(%rbp)
    movsd   24(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1176(%rbp)
    movsd   -1120(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rbx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1168(%rbp)

    /* UR: -1280 dens, -1272 momx, -1264 momy, -1256 momz, -1248 energy */
    mov     -1008(%rbp), %rbx
    movsd   -1064(%rbp), %xmm0
    movsd   %xmm0, -1280(%rbp)
    movsd   8(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1272(%rbp)
    movsd   16(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1264(%rbp)
    movsd   24(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1256(%rbp)
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rbx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1248(%rbp)

    /* FL: -1360 dens(=rL*uL), -1352 momx, -1344 momy, -1336 momz, -1328 energy */
    movsd   -1040(%rbp), %xmm0
    movsd   -1048(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1360(%rbp)
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -1056(%rbp), %xmm2
    movsd   %xmm2, -1352(%rbp)
    mov     -1000(%rbp), %rbx
    movsd   -1360(%rbp), %xmm2
    movsd   16(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1344(%rbp)
    movsd   -1360(%rbp), %xmm2
    movsd   24(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1336(%rbp)
    movsd   -1168(%rbp), %xmm2
    addsd   -1056(%rbp), %xmm2
    mulsd   -1048(%rbp), %xmm2
    movsd   %xmm2, -1328(%rbp)

    /* FR: -1440 dens, -1432 momx, -1424 momy, -1416 momz, -1408 energy */
    movsd   -1064(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1440(%rbp)
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -1080(%rbp), %xmm2
    movsd   %xmm2, -1432(%rbp)
    mov     -1008(%rbp), %rbx
    movsd   -1440(%rbp), %xmm2
    movsd   16(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1424(%rbp)
    movsd   -1440(%rbp), %xmm2
    movsd   24(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1416(%rbp)
    movsd   -1248(%rbp), %xmm2
    addsd   -1080(%rbp), %xmm2
    mulsd   -1072(%rbp), %xmm2
    movsd   %xmm2, -1408(%rbp)

    mov     -1016(%rbp), %eax
    test    %eax, %eax
    jz      .Lriemann_hllc

    movsd   -1104(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhll_left
    movsd   -1112(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lhll_right

    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_mid_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1360(%rbp,%r9), %xmm0
    movsd   -1440(%rbp,%r9), %xmm1
    movsd   -1112(%rbp), %xmm3
    movsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -1104(%rbp), %xmm5
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm4
    mulsd   %xmm3, %xmm5
    movsd   -1280(%rbp,%r9), %xmm6
    movsd   -1200(%rbp,%r9), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    movsd   -1112(%rbp), %xmm0
    movsd   -1104(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhll_mid_loop

.Lhll_left:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_left_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1360(%rbp,%r9), %xmm0
    movsd   %xmm0, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhll_left_loop

.Lhll_right:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_right_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1440(%rbp,%r9), %xmm0
    movsd   %xmm0, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhll_right_loop

.Lriemann_hllc:
    movsd   -1104(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_slneg
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_sl_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1360(%rbp,%r9), %xmm0
    movsd   %xmm0, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhllc_sl_loop

.Lhllc_slneg:
    movsd   -1112(%rbp), %xmm0
    subsd   -1072(%rbp), %xmm0
    movsd   %xmm0, -1448(%rbp)
    movsd   -1064(%rbp), %xmm1
    mulsd   -1072(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1456(%rbp)

    movsd   -1104(%rbp), %xmm0
    subsd   -1048(%rbp), %xmm0
    movsd   %xmm0, -1464(%rbp)
    movsd   -1040(%rbp), %xmm1
    mulsd   -1048(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1472(%rbp)

    movsd   -1456(%rbp), %xmm0
    subsd   -1472(%rbp), %xmm0
    addsd   -1056(%rbp), %xmm0
    subsd   -1080(%rbp), %xmm0
    movsd   %xmm0, -1480(%rbp)

    movsd   -1064(%rbp), %xmm0
    mulsd   -1448(%rbp), %xmm0
    movsd   -1040(%rbp), %xmm1
    mulsd   -1464(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1480(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -1488(%rbp)

    movsd   -1104(%rbp), %xmm0
    subsd   -1488(%rbp), %xmm0
    movsd   %xmm0, -1496(%rbp)
    movsd   -1112(%rbp), %xmm0
    subsd   -1488(%rbp), %xmm0
    movsd   %xmm0, -1504(%rbp)

    movsd   -1488(%rbp), %xmm0
    subsd   -1048(%rbp), %xmm0
    movsd   -1040(%rbp), %xmm1
    mulsd   -1464(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -1056(%rbp), %xmm1
    movsd   %xmm1, -1512(%rbp)

    movsd   -1488(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_qsneg

    /* S=SL, U=UL(-1200), FF=FL(-1360) */
    movsd   -1104(%rbp), %xmm0
    movsd   %xmm0, -1520(%rbp)
    movsd   -1200(%rbp), %xmm0
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   %xmm0, -1560(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   %xmm1, -1552(%rbp)
    movsd   -1184(%rbp), %xmm0
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   %xmm0, -1544(%rbp)
    movsd   -1176(%rbp), %xmm0
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   %xmm0, -1536(%rbp)
    movsd   -1168(%rbp), %xmm0
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   -1512(%rbp), %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   -1056(%rbp), %xmm2
    mulsd   -1048(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -1496(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1528(%rbp)

    lea     -1200(%rbp), %r12
    lea     -1360(%rbp), %r13
    jmp     .Lhllc_compute

.Lhllc_qsneg:
    movsd   -1112(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_srneg

    /* S=SR, U=UR(-1280), FF=FR(-1440) */
    movsd   -1112(%rbp), %xmm0
    movsd   %xmm0, -1520(%rbp)
    movsd   -1280(%rbp), %xmm0
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   %xmm0, -1560(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   %xmm1, -1552(%rbp)
    movsd   -1264(%rbp), %xmm0
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   %xmm0, -1544(%rbp)
    movsd   -1256(%rbp), %xmm0
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   %xmm0, -1536(%rbp)
    movsd   -1248(%rbp), %xmm0
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   -1512(%rbp), %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   -1080(%rbp), %xmm2
    mulsd   -1072(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -1504(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1528(%rbp)

    lea     -1280(%rbp), %r12
    lea     -1440(%rbp), %r13
    jmp     .Lhllc_compute

.Lhllc_srneg:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_srneg_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1440(%rbp,%r9), %xmm0
    movsd   %xmm0, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhllc_srneg_loop

.Lhllc_compute:
    /* US stored at -1560(dens),-1552(momx),-1544(momy),-1536(momz),-1528(energy)
       which corresponds to field order dens,momx,momy,momz,energy -> offsets
       -1560,-1552,-1544,-1536,-1528 i.e. base -1560 + 8*idx
       r12 = pointer to U (5 doubles), r13 = pointer to FF (5 doubles) */
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_compute_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    shl     $3, %r9
    movsd   -1560(%rbp,%r9), %xmm0
    movsd   (%r12,%r9), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1520(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   (%r13,%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%r9)
    inc     %r8d
    jmp     .Lhllc_compute_loop

.Lriemann_ret:
    ret

    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0
.Lfabsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0
.Leps99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linv01:
    .double 10.0
.Linv05:
    .double 2.0
.Lone:
    .double 1.0
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lr1312:
    .double 1.0833333333333333
.Lquarter:
    .double 0.25
.Lem36:
    .double 1e-36
.Lp01:
    .double 0.1
.Lp06:
    .double 0.6
.Lp03:
    .double 0.3
.Lc26:
    .double 0.3333333333333333
.Cm76:
    .double -1.1666666666666667
.Lc116:
    .double 1.8333333333333333
.Cm16:
    .double -0.16666666666666666
.Lc56:
    .double 0.8333333333333333
.Lhalf:
    .double 0.5
