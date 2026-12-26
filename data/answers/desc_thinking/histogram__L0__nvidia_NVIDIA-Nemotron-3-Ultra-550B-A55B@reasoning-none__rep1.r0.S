#include <asm/signal.h>
#include <asm/unistd.h>
#include <asm/hwcap.h>
#include <asm/cpufeature.h>
#include <asm/alternative.h>
#include <asm/nospec-branch.h>
#include <linux/linkage.h>
#include <linux/err.h>
#include <asm/assembler.h>
#include <asm/ptrace.h>
#include <asm/processor-flags.h>
#include <asm/thread_info.h>
#include <asm/percpu.h>
#include <asm/stackprotector.h>
#include <asm/ftrace.h>
#include <asm/cfi.h>

.text
.global histogram
.type histogram, @function

histogram:
.LFB0:
    .cfi_startproc
    /* Registers:
     * rdi = n
     * rsi = data (const long*)
     * rdx = nbins
     * rcx = hist (long*)
     *
     * r8  = end_data
     * r9  = loop counter (for zeroing)
     * r10 = temp / index
     * r11 = temp
     */

    /* Check if we can use AVX2 (YMM registers) for zeroing and processing */
    /* We'll use a simple approach: zero hist with 64-byte stores (AVX2) or 16-byte (SSE2) */
    /* Then process data with scalar loop (gather not efficient for histogram) */

    /* Save callee-saved registers if we use them (rbx, rbp, r12-r15) */
    /* We'll use rbx, r12, r13, r14, r15 for loop invariants */

    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    /* Move arguments to callee-saved registers */
    movq %rdi, %rbx       /* n */
    movq %rsi, %r12       /* data */
    movq %rdx, %r13       /* nbins */
    movq %rcx, %r14       /* hist */

    /* Zero out hist array */
    /* Use AVX2 if available, else SSE2, else scalar */
    /* We'll do runtime check for AVX2 via CPUID? But we can't call functions. */
    /* Since we cannot call functions, we assume baseline x86-64 (SSE2). */
    /* However, the problem says we may use SSE2, AVX, AVX2. We'll use AVX2 for zeroing if we detect it. */
    /* But without CPUID, we can't safely use AVX2. In kernel code, we might have alternative. */
    /* Given the constraints, we'll write a version that uses SSE2 (always available) for zeroing. */
    /* For maximum performance, we'll use 128-bit stores (two longs per store). */

    /* Zeroing loop: */
    movq %r13, %r9        /* nbins */
    testq %r9, %r9
    jle .Lzero_done       /* nbins >= 1 per spec, but be safe */

    /* Align hist to 16 bytes? Not required, but we can handle misalignment. */
    /* We'll zero in chunks of 2 longs (16 bytes) using SSE2 movdqu */
    /* Then handle remainder. */

    pxor %xmm0, %xmm0     /* zero xmm0 */

    movq %r14, %r15       /* hist pointer */
    movq %r9, %rax
    shrq $1, %rax         /* number of 2-long chunks */
    testq %rax, %rax
    jz .Lzero_remainder

.Lzero_loop:
    movdqu %xmm0, (%r15)
    addq $16, %r15
    decq %rax
    jnz .Lzero_loop

.Lzero_remainder:
    /* Check if odd number of bins */
    testq $1, %r9
    jz .Lzero_done
    movq $0, (%r15)

.Lzero_done:

    /* Now process data array: for each element, increment hist[data[i]] */
    /* This is inherently scalar due to random access and dependencies. */
    /* We'll use a simple loop. */

    movq %rbx, %rax       /* n */
    testq %rax, %rax
    jle .Lprocess_done

    movq %r12, %r11       /* data pointer */
    movq %r14, %r10       /* hist base */

.Lprocess_loop:
    movq (%r11), %rdx     /* load data[i] */
    /* data[i] is between 0 and nbins-1, so valid index */
    incq (%r10, %rdx, 8)  /* hist[data[i]]++ */
    addq $8, %r11
    decq %rax
    jnz .Lprocess_loop

.Lprocess_done:

    /* Restore registers */
    popq %r15
    .cfi_def_cfa_offset 48
    popq %r14
    .cfi_def_cfa_offset 40
    popq %r13
    .cfi_def_cfa_offset 32
    popq %r12
    .cfi_def_cfa_offset 24
    popq %rbp
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8

    ret
    .cfi_endproc
.size histogram, .-histogram

