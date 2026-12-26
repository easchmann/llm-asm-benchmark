.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers and align stack.
     * System V ABI: on entry RSP ≡ 8 (mod 16).  Pushing 5 registers
     * (RBX, R12, R13, R14, R15) makes RSP 16-byte aligned.
     * ------------------------------------------------------------ */
    pushq   %rbx            /* alignment helper (callee-saved) */
    pushq   %r12            /* keys base address */
    pushq   %r13            /* idx  base address */
    pushq   %r14            /* q (number of keys) */
    pushq   %r15            /* sorted base address */

    /* ------------------------------------------------------------
     * Argument register mapping (System V AMD64 ABI):
     *   RDI = n,        RSI = sorted,  RDX = q,
     *   RCX = keys,     R8  = idx
     * Move them to non-volatile registers for the outer loop.
     * ------------------------------------------------------------ */
    movq    %rdi, %r10      /* R10 = n (size of sorted) */
    movq    %rsi, %r15      /* R15 = sorted */
    movq    %rdx, %r14      /* R14 = q */
    movq    %rcx, %r12      /* R12 = keys */
    movq    %r8,  %r13      /* R13 = idx */

    /* ------------------------------------------------------------
     * Outer loop: iterate over all keys (i = 0 … q-1)
     * ------------------------------------------------------------ */
    xorq    %r9, %r9        /* R9 = i = 0 */

.Louter_loop:
    cmpq    %r14, %r9       /* i < q ? */
    jge     .Louter_done    /* exit if i >= q */

    /* Load current key: key = keys[i] */
    movq    (%r12,%r9,8), %r11   /* R11 = key */

    /* --------------------------------------------------------
     * Binary search for lower_bound of key in sorted[0..n-1]
     *   low  = 0 (RAX)
     *   high = n (R8)
     * Invariant: answer ∈ [low, high]
     * -------------------------------------------------------- */
    xorq    %rax, %rax      /* low = 0 */
    movq    %r10, %r8       /* high = n */

.Lbinary_loop:
    cmpq    %r8, %rax       /* low < high ? */
    jge     .Lbinary_done   /* done when low >= high */

    /* mid = (low + high) >> 1  (unsigned shift works for non-negative) */
    movq    %rax, %rcx
    addq    %r8, %rcx
    shrq    $1, %rcx        /* RCX = mid */

    /* val = sorted[mid] */
    movq    (%r15,%rcx,8), %rdx   /* RDX = sorted[mid] */

    /* if key <= val  then high = mid else low = mid + 1 */
    cmpq    %rdx, %r11      /* compare key (R11) with val (RDX) */
    jg      .Lkey_greater   /* key > val  (signed comparison) */

    /* key <= val */
    movq    %rcx, %r8       /* high = mid */
    jmp     .Lbinary_loop

.Lkey_greater:
    leaq    1(%rcx), %rax   /* low = mid + 1 */
    jmp     .Lbinary_loop

.Lbinary_done:
    /* Result (low) is in RAX. Store into idx[i]. */
    movq    %rax, (%r13,%r9,8)

    /* Next key */
    incq    %r9
    jmp     .Louter_loop

.Louter_done:
    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return.
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
