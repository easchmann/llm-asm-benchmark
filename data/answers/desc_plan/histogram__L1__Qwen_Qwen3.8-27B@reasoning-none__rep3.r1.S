/*
 * histogram - x86-64 assembly implementation
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 */

.text
.globl histogram
.type histogram, @function

histogram:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* Setup:
       %r12 = base of hist
       %r13 = counter for zeroing loop (nbins)
       %rax = moving pointer for zeroing loop
    */
    movq    %rcx, %r12      /* r12 = hist base */
    movq    %rdx, %r13      /* r13 = nbins */
    movq    %rcx, %rax      /* rax = current write pointer for zeroing */

    /* Zero out hist[0..nbins-1] */
    /* Use SSE2 to zero 16 bytes (2 longs) at a time when possible */
    /* movups is safe for unaligned 16-byte ops */

zero_loop:
    cmpq    $2, %r13
    jb      zero_tail       /* if nbins < 2, go to scalar tail */

    /* Zero 16 bytes */
    pxor    %xmm0, %xmm0
    movups  %xmm0, (%rax)
    addq    $16, %rax
    subq    $2, %r13
    jmp     zero_loop

zero_tail:
    testq   %r13, %r13
    jz      zero_done

    /* One element left */
    movq    $0, (%rax)
    addq    $8, %rax
    subq    $1, %r13

zero_done:
    /* Now main histogram loop */
    /* %rbx = i (loop counter 0..n-1)
       %r8  = pointer to data[i]
       %rdi = n
       %r12 = hist base
    */
    movq    $0, %rbx
    movq    %rsi, %r8       /* r8 = data pointer */

main_loop:
    cmpq    %rdi, %rbx
    jge     main_done       /* if i >= n, exit */

    /* Load data[i] into rax */
    movq    (%r8), %rax

    /* Compute address of hist[data[i]] */
    /* hist is in r12, index is rax, stride 8 */
    lea     (%r12, %rax, 8), %rcx

    /* Increment hist[data[i]] */
    lock    addq    $1, (%rcx)

    /* Advance pointers and counters */
    addq    $8, %r8
    incq    %rbx

    jmp     main_loop

main_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size histogram, .-histogram
