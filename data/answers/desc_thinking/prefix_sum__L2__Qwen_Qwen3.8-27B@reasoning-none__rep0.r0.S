/*
 * prefix_sum: compute inclusive prefix sum
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = out
 *
 * Uses SSE2 128-bit integer additions for parallelism.
 * We process 2 elements at a time using packed 128-bit add,
 * but since prefix sum is sequential, we need to handle
 * carry between the two halves of each 128-bit operation.
 *
 * Actually, with a 128-bit register holding two 64-bit values,
 * we can do a parallel prefix sum within the 128-bit block:
 *   lo = a[2i]
 *   hi = a[2i+1]
 *   After adding to previous running sum (p_lo, p_hi):
 *   new_lo = p_lo + lo
 *   new_hi = p_hi + hi + (carry from p_lo+lo? No, these are separate)
 *
 * Wait, the problem is that a[2i+1] depends on a[2i]'s contribution
 * to the running total. The prefix sum is strictly sequential:
 *   out[i] = out[i-1] + a[i]
 *
 * So within a pair (a[2i], a[2i+1]):
 *   out[2i]   = run + a[2i]
 *   out[2i+1] = out[2i] + a[2i+1] = run + a[2i] + a[2i+1]
 *
 * If we keep `run` in xmm0 as (run_lo, run_hi) where:
 *   run_lo = the running sum up to the previous pair
 *   run_hi = unused / doesn't matter
 *
 * Hmm, this is tricky. Let me think differently.
 *
 * We can maintain a single 64-bit running sum. For each pair:
 *   s0 = run + a[2i]
 *   s1 = s0 + a[2i+1]
 *
 * Using SSE:
 *   Load a[2i], a[2i+1] into xmm1 as (lo=a[2i], hi=a[2i+1])
 *   We have run in a scalar register, say rax.
 *   s0 = run + a[2i]  -> scalar add
 *   s1 = s0 + a[2i+1] -> scalar add
 *
 * That doesn't parallelize well. Let's just do a simple loop
 * with scalar additions. It's the most straightforward.
 *
 * Actually, let me use a simple loop with rax as the running sum.
 */

    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    // rdi = n
    // rsi = a
    // rdx = out

    // Save callee-saved registers we'll use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    mov    %rsi, %r12      // r12 = a
    mov    %rdx, %r13      // r13 = out
    mov    %rdi, %r14      // r14 = n

    xor    %rax, %rax      // rax = running sum = 0
    xor    %rbx, %rbx      // rbx = index i = 0

    // We'll use r12 for a pointer, r13 for out pointer
    // and iterate.

loop_start:
    // Check if rbx < r14
    cmp    %rbx, %r14
    jge    .Ldone

    // Load a[rbx]
    mov    (%r12,%rbx,8), %rcx

    // rax = rax + rcx
    add    %rcx, %rax

    // Store to out[rbx]
    mov    %rax, (%r13,%rbx,8)

    // Increment rbx
    inc    %rbx

    jmp    loop_start

.Ldone:
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size prefix_sum, .-prefix_sum
