/*
 * x86-64 assembly implementation of histogram
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 calling convention inputs:
 *   rdi: n
 *   rsi: data
 *   rdx: nbins
 *   rcx: hist
 */

    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Parameters to registers
    movq %rdi, %r15        // r15 = n
    movq %rsi, %r14        // r14 = data
    movq %rdx, %r13        // r13 = nbins
    movq %rcx, %r12        // r12 = hist

    /* --- Part 1: Zero out hist array --- */
    movq %r12, %rdi        // dest = hist
    xorl %eax, %eax        // fill value = 0
    movq %r13, %rcx        // count = nbins
    rep stosq              // zeros hist[0..nbins-1]

    /* --- Part 2: Histogram loop --- */
    xorl %ecx, %ecx        // i = 0
.Lloop:
    cmpq %r15, %rcx
    jge .Ldone
    movq (%r14, %rcx, 8), %rax    // rax = data[i]
    incq (%r12, %rax, 8)          // hist[data[i]]++
    incq %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size histogram, .-histogram
