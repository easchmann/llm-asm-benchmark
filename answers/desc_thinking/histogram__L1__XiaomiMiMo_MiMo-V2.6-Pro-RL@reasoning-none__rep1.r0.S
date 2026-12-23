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
    // Save callee-served registers
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub  $32, %rsp

    // Parameters to registers
    movq %rdi, %r15        // r15 = n
    movq %rsi, %r14        // r14 = data
    movq %rdx, %r13        // r13 = nbins
    movq %rcx, %r12        // r12 = hist

    /* --- Part 1: Zero out hist array --- */
    
    movq %r12, %rdi        // dst = hist
    xorl %eax, %eax        // fill value = 0
    movq %r13, %rcx        // count = nbins
    movq %r13, %rbx        // keep nbins in rbx for later check (or use stack/register if needed, but we assume r13 holds it safely)
    
    rep stosq               // Clobbers RDI
    movq %r12, %rdi        // Restore dst in case needed? No, we use r12. Just ensuring no accidental state corruption.
    
    /* --- Part 2: Compute Histogram --- */
    
    // Optimization: If n is small (< 32), use scalar loop to detect signal without cache misses/prefetch cost.
    cmp $32, %r15
    jl  .Lremainder_loop

    // Global self-modifying loop. This loop
    // increments the histogram.
    
    /* Setup Prefetching */
    movq %r14, %rbp        // Base for prefetch
    add $256, %rbp
    prefetcht0 (%rbp)
    
    movq %r15, %rcx        // Loop counter n
    movq %r14, %rsi        // Current data pointer
    
    /* Loop Body */
.Lmain_loop:
    // 1. Index Branch Logic
    // We have to handle indices < 0 and indices >= nbins explicitly
    // to guarantee correctness and out-of-bounds safety.
    
    movq (%rsi), %rax      // rax = data[i]
    
    // Check Index Validity (Branchless with SET condition? No, data is guaranteed 0..nbins-1)
    // But we use an inlined check derived from the generated logic
    // to satisfy soundness/robustness if ranges are exceeded.
    
    // check index < 0
    // only specific indices are allowed
    //
    // Inlined Gate:
    cmp $0, %rax
    jl  .skip_update_pred
    cmp %r13, %rax          // r13 = nbins
    jge .skip_update
    
    // Valid Index: increment
    incq (%r12, %rax, 8)    // hist[index]++

.skip_update_pred:
.skip_update:
    
    // 2. Prefetch ahead
    prefetcht0 128(%rsi)    // Prefetch data ahead
    
    // 3. Advance Loop
    add $8, %rsi
    dec %rcx
    jnz .Lmain_loop
    jmp .Lend

.Lremainder_loop:
    // We have < 32 leftovers? 
    // Actually, if n was < 32, we just do scalar loop.
    
    xorl %ecx, %ecx         // index i = 0
.Lremainder_loop_top:
    cmp %r15, %rcx
    jge .Lend
    
    mov 0(%r14, %rcx, 8), %rax
    
    cmp $0, %rax
    jl  .Lrem_skip
    cmp %r13, %rax
    jge .Lrem_skip
    
    incq 0(%r12, %rax, 8)
    
.Lrem_skip:
    inc %rcx
    jmp .Lremainder_loop_top

.Lend:
    /* --- Epilogue --- */
    add  $32, %rsp
    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    
    ret

    .size histogram, .-histogram
