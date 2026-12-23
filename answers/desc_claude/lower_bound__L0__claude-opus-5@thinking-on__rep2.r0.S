    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* ---- one lane of the irregular first step -------------------------- */
/*  %r13 = sorted[p0] (loop invariant), %r12 = delta                    */
.macro LB_FIRST b, ko
    xor     \b, \b
    cmp     \ko(%r14), %r13         /* r13 - key : "l" <=> sorted[p0] < key */
    cmovl   %r12, \b
.endm

/* ---- one lane of one halving step ---------------------------------- */
/*  %rdi = s                                                            */
.macro LB_STEP b, ko
    lea     (\b,%rdi), %r12         /* probe = base + s */
    mov     (%rsi,%r12,8), %r13     /* sorted[probe]    */
    cmp     \ko(%r14), %r13
    cmovl   %r12, \b                /* if sorted[probe] < key: base = probe */
.endm

/* ---- one lane of the final +1 and the store ------------------------ */
.macro LB_FINAL b, ko, io
    mov     (%rsi,\b,8), %r13       /* sorted[base] */
    lea     1(\b), %r12
    cmp     \ko(%r14), %r13
    cmovl   %r12, \b
    mov     \b, \io(%r15)
.endm

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx            */
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp               /* 0: step   8: delta   16: sorted[p0] */

    movq    %rcx, %r14              /* keys */
    movq    %r8,  %r15              /* idx  */

    testq   %rdx, %rdx
    jle     .Lret
    testq   %rdi, %rdi
    jle     .Lzerofill              /* defensive: empty array -> all zeros */

    /* step = bit_floor(n) */
    bsrq    %rdi, %rcx
    movq    $1, %rax
    shlq    %cl, %rax
    movq    %rax, (%rsp)            /* step */

    movq    %rdi, %r9
    subq    %rax, %r9
    movq    %r9, 8(%rsp)            /* delta = n - step */

    leaq    -1(%rdi), %r10          /* n-1 */
    movq    %rax, %r11
    cmpq    %r10, %r11
    cmovg   %r10, %r11              /* p0 = min(step, n-1) */
    movq    (%rsi,%r11,8), %r13
    movq    %r13, 16(%rsp)          /* sorted[p0] */

    cmpq    $8, %rdx
    jl      .Ltail

/* ================= 8 queries at a time ============================== */
.Lgroup:
    movq    16(%rsp), %r13          /* sorted[p0] */
    movq    8(%rsp), %r12           /* delta      */
    LB_FIRST %rax, 0
    LB_FIRST %rbx, 8
    LB_FIRST %rcx, 16
    LB_FIRST %rbp, 24
    LB_FIRST %r8,  32
    LB_FIRST %r9,  40
    LB_FIRST %r10, 48
    LB_FIRST %r11, 56

    movq    (%rsp), %rdi
    shrq    $1, %rdi                /* s = step/2 */
    jz      .Lgfin
.Lgstep:
    LB_STEP %rax, 0
    LB_STEP %rbx, 8
    LB_STEP %rcx, 16
    LB_STEP %rbp, 24
    LB_STEP %r8,  32
    LB_STEP %r9,  40
    LB_STEP %r10, 48
    LB_STEP %r11, 56
    shrq    $1, %rdi
    jnz     .Lgstep
.Lgfin:
    LB_FINAL %rax, 0,  0
    LB_FINAL %rbx, 8,  8
    LB_FINAL %rcx, 16, 16
    LB_FINAL %rbp, 24, 24
    LB_FINAL %r8,  32, 32
    LB_FINAL %r9,  40, 40
    LB_FINAL %r10, 48, 48
    LB_FINAL %r11, 56, 56

    addq    $64, %r14
    addq    $64, %r15
    subq    $8, %rdx
    cmpq    $8, %rdx
    jge     .Lgroup

    testq   %rdx, %rdx
    jle     .Lret

/* ================= scalar tail (1..7 queries) ======================= */
.Ltail:
    movq    16(%rsp), %r13          /* sorted[p0] */
    movq    8(%rsp), %r12           /* delta      */
    movq    (%r14), %r8             /* key        */
    xorl    %eax, %eax
    cmpq    %r8, %r13
    cmovl   %r12, %rax              /* base = (sorted[p0] < key) ? delta : 0 */

    movq    (%rsp), %rdi
    shrq    $1, %rdi
    jz      .Ltfin
.Ltstep:
    leaq    (%rax,%rdi), %r12
    movq    (%rsi,%r12,8), %r13
    cmpq    %r8, %r13
    cmovl   %r12, %rax
    shrq    $1, %rdi
    jnz     .Ltstep
.Ltfin:
    movq    (%rsi,%rax,8), %r13
    leaq    1(%rax), %r12
    cmpq    %r8, %r13
    cmovl   %r12, %rax
    movq    %rax, (%r15)

    addq    $8, %r14
    addq    $8, %r15
    decq    %rdx
    jnz     .Ltail

.Lret:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lzerofill:
    xorl    %eax, %eax
.Lzf:
    movq    %rax, (%r15)
    addq    $8, %r15
    decq    %rdx
    jnz     .Lzf
    jmp     .Lret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
