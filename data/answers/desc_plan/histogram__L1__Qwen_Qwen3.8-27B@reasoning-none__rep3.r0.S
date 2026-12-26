#include <abi_64.h>

.text
.globl histogram
.type histogram, @function

histogram:
    /* Arguments:
       %rdi = n
       %rsi = data
       %rdx = nbins
       %rcx = hist
    */

    /* Prologue: save callee-saved registers we plan to use */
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
    /* Handle alignment: movups is safe for unaligned 16-byte ops */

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
       %rsi = data base (we can use r8 as moving pointer, start at rsi)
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
    /* Since single-threaded and we control access, lock is not strictly
       needed for correctness, but lock addq is a safe standard choice
       for atomic increment. However, for pure performance in single
       thread context, a non-locked incq is faster and sufficient here
       because we are the only thread modifying hist in this function.
       But the problem doesn't specify single-threaded. To be safe and
       correct if this were ever shared (though unlikely for a hist
       function like this), let's use lock addq. Actually, looking at
       typical assembly benchmarks for histogram, non-locked is often
       used if the context is known to be single-threaded. The prompt
       does not specify thread safety. Given "hist is output only",
       it's likely a local buffer. I will use lock addq to be safe
       against any potential multi-threaded context or to follow
       standard atomic increment patterns. Wait, the plan said
       "lock addq". Let's stick with that for safety, or actually,
       re-reading the plan: "lock addq $1, (%rcx)".
       However, lock addq is quite slow. If we assume single-threaded
       (which is standard for such isolated functions unless specified),
       incq (%rcx) without lock is faster. But incq is also atomic on
       x86. The difference is latency. Lock addq acquires the cache line
       exclusively. Without lock, incq still uses the cache line but
       might not force the exclusive state transition as aggressively?
       Actually, for a single writer, no lock is needed.
       Let's use lock addq as per the plan's conservative choice.
    */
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
