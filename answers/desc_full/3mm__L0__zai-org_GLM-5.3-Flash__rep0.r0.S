# mm3 - chained matrix multiply with three matrix products.
# G = E * F where E = A*B and F = C*D.
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX (256-bit) for the inner (column) loops.

    .text
    .globl mm3
    .type  mm3,@function

# ---------------------------------------------------------------------------
# Macro: performs  OUT = MUL * ACC
#   OUT  : rows x cols    (row i zeroed, then accumulated)
#   MUL  : rows x inner   (row i = MUL + i*inner)
#   ACC  : inner x cols   (row k = ACC + k*cols)
#   ROWS, INNER, COLS : registers holding the sizes
#   MULB, ACCB, OUTB  : memory operands (stack slots) holding the base pointers
#   TAG               : unique label suffix (1/2/3)
#
# Uses: %r10 = i (row index), %r9 = k (inner index),
#       %rax %rcx %rdx %rsi %rdi %r11 as scratch,
#       %ymm0 (zero), %ymm1 (broadcast scalar), %ymm2 (temp)
# ---------------------------------------------------------------------------
.macro MMA ROWS, INNER, COLS, MULB, ACCB, OUTB, TAG
    xor     %r10d, %r10d                    # i = 0
.LmmI\TAG:
    cmp     \ROWS, %r10
    jge     .LmmD\TAG

    # ---- zero OUT row i ---------------------------------------------------
    mov     %r10, %rax
    imul    \COLS, %rax
    shl     $3, %rax
    mov     \OUTB, %rsi
    add     %rax, %rsi                      # rsi = OUT + i*cols (elements -> bytes)
    vpxor   %xmm0, %xmm0, %xmm0
    mov     \COLS, %rcx
.LmmZ\TAG:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .LmmZ\TAG

    # ---- rdi = MUL row i base --------------------------------------------
    mov     %r10, %rax
    imul    \INNER, %rax
    shl     $3, %rax
    mov     \MULB, %rdi
    add     %rax, %rdi

    xor     %r9d, %r9d                      # k = 0
.LmmK\TAG:
    cmp     \INNER, %r9
    jge     .LmmNextI\TAG

    # broadcast MUL[i][k] into all lanes
    vbroadcastsd (%rdi), %ymm1

    # ---- rdx = ACC row k base --------------------------------------------
    mov     %r9, %rax
    imul    \COLS, %rax
    shl     $3, %rax
    mov     \ACCB, %rdx
    add     %rax, %rdx

    # ---- rsi = OUT row i base --------------------------------------------
    mov     %r10, %rax
    imul    \COLS, %rax
    shl     $3, %rax
    mov     \OUTB, %rsi
    add     %rax, %rsi

    # ---- vector loop: multiples of 4 doubles ------------------------------
    mov     \COLS, %r11
    and     $-4, %r11
    mov     %r11, %rcx
    test    %rcx, %rcx
    jz      .LmmRest\TAG
.LmmV\TAG:
    vmovups (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  (%rsi), %ymm2, %ymm2
    vmovups %ymm2, (%rsi)
    add     $32, %rdx
    add     $32, %rsi
    dec     %rcx
    jnz     .LmmV\TAG

    # ---- scalar remainder: 1..3 doubles -----------------------------------
.LmmRest\TAG:
    mov     \COLS, %rcx
    and     $3, %rcx
    jz      .LmmCont\TAG
.LmmS\TAG:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  (%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdx
    add     $8, %rsi
    dec     %rcx
    jnz     .LmmS\TAG

.LmmCont\TAG:
    add     $8, %rdi                        # advance MUL row pointer
    inc     %r9
    jmp     .LmmK\TAG

.LmmNextI\TAG:
    inc     %r10
    jmp     .LmmI\TAG
.LmmD\TAG:
.endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack: 8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 40+8(%rsp)=G
# ---------------------------------------------------------------------------
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    sub     $8, %rsp                        # local slot for E base pointer

    mov     %r9,  -48(%rbp)                 # save E base pointer
    mov     %rdi, %r13                      # ni
    mov     %rsi, %r14                      # nj
    mov     %rdx, %r15                      # nk
    mov     %rcx, %rbx                      # nl
    mov     %r8,  %r12                      # nm

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MMA     %r13, %r15, %r14, 16(%rbp), 24(%rbp), -48(%rbp), 1

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MMA     %r14, %r12, %rbx, 40(%rbp), 48(%rbp), 32(%rbp), 2

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MMA     %r13, %r14, %rbx, -48(%rbp), 32(%rbp), 56(%rbp), 3

    add     $8, %rsp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size   mm3, .-mm3
