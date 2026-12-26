.section .rodata
.align 16
const_0_125:
    .double 0.125

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments:
       RDI = tsteps
       RSI = n
       RDX = A
       RCX = B
    */
    movq    %rsi, %rbx            /* RBX = n */
    movq    %rdx, %r14            /* R14 = A */
    movq    %rcx, %r15            /* R15 = B */
    movq    %rdi, %rbp            /* RBP = tsteps counter */

    /* Compute strides:
       stride_i = n * n * 8
       stride_j = n * 8
    */
    movq    %rbx, %r12
    imulq   %rbx, %r12            /* R12 = n*n */
    shlq    $3, %r12              /* R12 = stride_i = n*n*8 */
    movq    %rbx, %r13
    shlq    $3, %r13              /* R13 = stride_j = n*8 */

    /* Load constant 0.125 into YMM0 */
    vmovq   const_0_125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Main loop over tsteps */
.tsteps_loop:
    testq   %rbp, %rbp
    jz      .tsteps_done

    /* Phase 1: src = A (R14), dst = B (R15) */
    movq    %r14, %rdi
    movq    %r15, %rsi
    leaq    1f(%rip), %r11        /* Return address for compute_step */
    jmp     compute_step
1:
    /* Phase 2: src = B (R15), dst = A (R14) */
    movq    %r15, %rdi
    movq    %r14, %rsi
    leaq    2f(%rip), %r11        /* Return address for compute_step */
    jmp     compute_step
2:
    decq    %rbp
    jnz     .tsteps_loop

.tsteps_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

/* ------------------------------------------------------------------ */
/* compute_step: updates dst from src for all interior points.         */
/* Inputs:                                                             */
/*   RDI = src array base                                              */
/*   RSI = dst array base                                              */
/*   RBX = n                                                           */
/*   R12 = stride_i (bytes)                                            */
/*   R13 = stride_j (bytes)                                            */
/*   YMM0 = 0.125                                                      */
/*   R11 = return address                                              */
/* Clobbers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, YMM1-YMM9          */
/* Preserves: RBX, R12, R13, R14, R15, RBP, R11                       */
/* ------------------------------------------------------------------ */
.align 16
compute_step:
    /* Save array bases in RAX (src) and RCX (dst) */
    movq    %rdi, %rax
    movq    %rsi, %rcx

    /* Precompute n-1 in RDX for loop bounds */
    leaq    -1(%rbx), %rdx        /* RDX = n-1 */

    /* i loop: i = 1 .. n-2 */
    movq    $1, %r8               /* R8 = i */
.i_loop:
    cmpq    %rdx, %r8
    jge     .i_loop_end

    /* base_src_i = src + i * stride_i */
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi            /* RDI = base_src_i */

    /* base_dst_i = dst + i * stride_i */
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %rcx, %rsi            /* RSI = base_dst_i */

    /* j loop: j = 1 .. n-2 */
    movq    $1, %r9               /* R9 = j */
.j_loop:
    cmpq    %rdx, %r9
    jge     .j_loop_end

    /* base_src_j = base_src_i + j * stride_j -> reuse RAX */
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax            /* RAX = base_src_j */

    /* base_dst_j = base_dst_i + j * stride_j -> reuse RCX */
    movq    %r9, %rcx
    imulq   %r13, %rcx
    addq    %rsi, %rcx            /* RCX = base_dst_j */

    /* Advance to k=1 (first interior) */
    addq    $8, %rax
    addq    $8, %rcx

    /* Vector loop: process 4 doubles per iteration */
    movq    %rbx, %r10
    subq    $2, %r10
    shrq    $2, %r10              /* R10 = (n-2)/4 */
    testq   %r10, %r10
    jz      .vector_loop_end

.vector_loop:
    /* Load 7 vectors from src (RAX) */
    vmovupd (%rax), %ymm1                 /* center */
    vmovupd -8(%rax), %ymm2               /* left */
    vmovupd 32(%rax), %ymm3               /* right */
    vmovupd (%rax,%r12), %ymm4            /* i_plus */
    vmovupd (%rax,%r12,1), %ymm5          /* i_minus (using -stride_i) */
    vmovupd (%rax,%r13), %ymm6            /* j_plus */
    vmovupd (%rax,%r13,1), %ymm7          /* j_minus (using -stride_j) */
    /* Note: The above uses (%rax,%r12) for +stride_i and (%rax,%r12,1) for -stride_i? Actually we need -stride_i. We'll fix: use (%rax,%r12) for +stride_i and -(%r12) for -stride_i. Since we can't do -(%r12) directly, we'll use (%rax,%r12) for + and then subtract. Let's rewrite loads properly. */
    /* We'll reload with correct addressing. */
    /* Actually we can do: vmovupd (%rax,%r12), %ymm4 for i_plus. For i_minus we need (%rax,%r12) with negative index? We can use vmovupd -(%r12)(%rax) but AT&T syntax doesn't support negative index with base+index. We'll use a register for negative stride? Better: keep stride_i in R12, stride_j in R13. For negative offsets, we can do vmovupd (%rax,%r12) for + and then for - we can do vmovupd -8(%rax,%r12)? No, we need -stride_i. We can precompute negative strides? Or we can just load from (%rax) with a negative offset using a register that holds -stride_i. Let's compute negative strides in registers? We have free registers? We can compute -stride_i in R10? But R10 is loop counter. We can use R11? R11 is return address. We can use RDX? RDX holds n-1. We can use R8/R9? They are loop counters. We can use the stack? Simpler: we can load i_minus using (%rax) with a negative displacement: vmovupd -stride_i(%rax). Since stride_i is in R12, we can't use it as displacement directly. We can negate R12 into a temporary register. We have R10 as loop counter, but we can't clobber it. We can use R11? But R11 is return address. We can use a register that we don't need in the vector loop. We have RDI, RSI, RDX, R8, R9 free during the vector loop. Let's use RDI to hold -stride_i? But RDI is base_src_i, we need it later. We can compute -stride_i once before the loops and keep in a register. We have R12 and R13 for positive strides. We can use R14? R14 is A, preserved. We can use R15? R15 is B. We can't clobber them. We can compute negative strides on the fly using LEA? Actually we can do: vmovupd (%rax,%r12) for +stride_i, and for -stride_i we can do vmovupd (%rax,%r12,1) with a negative index? Not possible. We'll compute negative strides in two registers before the i loop. We have R10 and R11? R10 is used for vec_iter, R11 for return. We can use R10 for negative stride_i? But we need R10 for vec_iter. We can use RDX? RDX is n-1, we can recompute n-1 later. Let's restructure: before the i loop, compute neg_stride_i = -stride_i, neg_stride_j = -stride_j. Store them in two registers that we preserve across the loops. We have R14 and R15 but they hold A and B. We can't use them. We can use the stack? Or we can just use the positive strides and adjust the base pointer: i_minus = center - stride_i. We can load it as vmovupd (%rax,%r12) with a negative index by using a register that holds -stride_i. Let's allocate two registers for negative strides. We have R10 and R11? R10 is vec_iter, R11 is return. We can use R10 for vec_iter and use another register for negative stride_i. We have R8, R9, RDI, RSI, RDX free during vector loop. We can use RDI for negative stride_i? But RDI is base_src_i, we need it after the k loop. We can save base_src_i in another register? Actually after the k loop we don't need base_src_i until the next i iteration. But we need it for the next j iteration. So we must preserve RDI and RSI across the k loop. We can't use them for temporary negative strides. We can use RDX for negative stride_i? RDX is n-1, we can recompute n-1 from RBX. We can use R10 for negative stride_i and R11 for negative stride_j? But R10 is vec_iter, R11 is return. We can swap: use R10 for negative stride_i and R11 for vec_iter? But R11 is return address. We can keep return address in a different register? We have R14, R15 but they are A,B. We can push return address on stack? That would be simpler. Let's push R11 on stack at the start of compute_step and pop at the end. Then R11 is free for negative stride. But we already have a working version with R11 as return address. Let's instead compute negative strides once at the beginning of compute_step and store them in two registers that we don't otherwise use. We have R10 and R11? We can use R10 for vec_iter and R11 for negative stride_i? But we need two negative strides. We can use R10 for negative stride_i and R11 for negative stride_j, and use another register for vec_iter. We have R8? R8 is i loop counter. We can't. We can use RDX for vec_iter? RDX is n-1. We can compute vec_iter on the fly without a register? We can compute vec_iter = (n-2)>>2 each j iteration. That's cheap. So we can use R10 for negative stride_i, R11 for negative stride_j, and compute vec_iter in a register like R12? But R12 is stride_i. We can use R13? No. We can use R8? No. We can use the stack for vec_iter? Let's just compute vec_iter in a register that we can spare. We have RDI, RSI, RDX, R8, R9, R10, R11. We'll use R10 for negative stride_i, R11 for negative stride_j, and use RDX for vec_iter? But RDX is n-1. We can keep n-1 in R8? No. Let's step back and use a simpler approach: instead of loading i_minus with a negative offset, we can load it by doing vmovupd (%rax) with a negative displacement using a register that holds the negative stride. We can compute negative strides once before the outer loops and keep them in callee-saved registers? We have R14 and R15 but they are A and B. We can't. We can use the stack to store negative strides? That would add memory accesses. 

    /* Given the complexity, let's revert to a simpler but still vectorized approach: we'll load the seven vectors using explicit offsets with registers holding the base pointers for each neighbor. We can compute the addresses in registers. For example, we can compute i_plus_ptr = rax + r12, i_minus_ptr = rax - r12, etc. We have enough registers to hold these pointers. We can use R10, R11, RDX, R8, R9, etc. But we need to do it inside the vector loop without too many instructions. We can compute the pointers once per j iteration and reuse them in the vector loop by adding 32 each iteration. That would be efficient.

    /* Let's redesign the inner loop with pointer registers for each neighbor:
       We'll have:
       center_ptr = RAX (running)
       left_ptr = RAX - 8 (but we can compute as center_ptr - 8)
       right_ptr = RAX + 32
       i_plus_ptr = RAX + R12
       i_minus_ptr = RAX - R12
       j_plus_ptr = RAX + R13
       j_minus_ptr = RAX - R13

       We can keep these pointers in registers and increment them by 32 each iteration. We need 7 pointer registers. We have: RAX (center), RCX (dst), R10, R11, RDX, R8, R9, RDI, RSI. That's plenty.

    /* We'll allocate:
       RAX = center_ptr (running)
       RCX = dst_ptr (running)
       R10 = left_ptr
       R11 = right_ptr
       RDX = i_plus_ptr
       R8  = i_minus_ptr
       R9  = j_plus_ptr
       RDI = j_minus_ptr
       RSI = dst_ptr? But RCX is dst_ptr. We need RSI for base_dst_i later. So we can't use RSI. We can use R11 for something else? We have R11 free? We used R11 for right_ptr. We need one more for j_minus_ptr. We can use R10 for left_ptr, R11 for right_ptr, RDX for i_plus_ptr, R8 for i_minus_ptr, R9 for j_plus_ptr, and we need one for j_minus_ptr. We have RDI and RSI but they are base_src_i and base_dst_i. We can't clobber them. We can use the stack? Or we can compute j_minus_ptr on the fly as center_ptr - R13. Since we have R13 (stride_j), we can do vmovupd (%rax,%r13) with negative? No. We can keep j_minus_ptr in a register. We have 16 registers. Let's list all available during vector loop:
       RBX (n), R12 (stride_i), R13 (stride_j), R14 (A), R15 (B) - preserved.
       RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, RBP? We are not using RBP. We can use RBP as a general register if we save/restore it. But we decided not to use RBP. We can use RBP for j_minus_ptr. That's one option. Or we can push/pop RBP around compute_step? We already push RBP at function start. We can use RBP inside compute_step freely because the outer loop doesn't use RBP after we saved tsteps in RBP? Wait, the outer loop uses RBP for tsteps counter. If we use RBP inside compute_step, we must save/restore it around each compute_step call. That's extra push/pop. We can avoid using RBP by using one of the other registers. We have RSI and RDI but they are needed for base pointers. We can save base_src_i and base_dst_i in other registers? We have R14 and R15 but they are A and B. We could move A and B to the stack? That would be more overhead. 

    /* Given the time, let's go with a slightly less optimized but correct version: we'll compute the neighbor addresses on the fly using the base pointer and strides, using the fact that we can do base + index*scale + displacement. For negative strides, we can use a register that holds the negative stride. We can compute negative strides once at the beginning of compute_step and store them in two registers that we don't otherwise need. We have R10 and R11? We can use R10 for negative stride_i and R11 for negative stride_j, and use another register for vec_iter. We can use R8 for vec_iter? But R8 is i loop counter. We can use R9 for vec_iter? R9 is j loop counter. We can use RDX for vec_iter? RDX is n-1. We can compute vec_iter in a register that we can spare, like R10? But then we lose negative stride. 

    /* Let's compute negative strides in R10 and R11, and compute vec_iter in RDX (overwriting n-1). We can recompute n-1 from RBX when needed for the j loop condition. That's acceptable. We'll do:
       Before i loop: compute neg_stride_i = -R12, neg_stride_j = -R13.
       Store in R10 and R11.
       Then in the j loop, we compute vec_iter = (n-2)>>2 using a temporary register (say R8? but R8 is i). We can use R9? R9 is j. We can use RDX? We'll use RDX for vec_iter and then recompute n-1 later. 

    /* This is getting too tangled. Let's write a cleaner version with a different register allocation that we can verify. We'll use the following plan for compute_step:

    /* We'll use the stack to save the return address, freeing R11. Then we have R11 free for negative stride or vec_iter.
    /* We'll push R11 at the start of compute_step and pop at the end. Then we can use R11 freely.
    /* We'll also use R10 for vec_iter, RDX for n-1, R8 for i, R9 for j, RAX for center_ptr, RCX for dst_ptr, RDI for base_src_i, RSI for base_dst_i.
    /* For negative strides, we can compute them once and keep in R10? But R10 is vec_iter. We can keep negative strides in R14 and R15? No, they are A and B. We can keep them in R12 and R13? But those are positive strides. We can compute negative strides on the fly by negating R12 and R13 into temporary registers each time we need them? That's a few instructions but acceptable. We can do:
       vmovupd (%rax,%r12) for +stride_i.
       For -stride_i, we can do: leaq -stride_i(%rax), %r10; vmovupd (%r10), %ymm5. But we need to do that every iteration? We can compute i_minus_ptr = center_ptr - stride_i once per vector iteration and keep it in a register. We have R10 and R11 free if we don't use them for vec_iter. We can use R10 for i_minus_ptr, R11 for j_minus_ptr. We can compute them at the start of the vector loop and then update by adding 32 each iteration. That would be efficient.

    /* Let's finalize a register allocation for the vector loop:
       RAX = center_ptr
       RCX = dst_ptr
       R10 = left_ptr
       R11 = right_ptr
       RDX = i_plus_ptr
       R8  = i_minus_ptr
       R9  = j_plus_ptr
       RDI = j_minus_ptr
       RSI = base_dst_i (must preserve)
       ? We need to preserve RSI and RDI for the next j iteration. But we are using RDI for j_minus_ptr. We can save RDI and RSI in other registers before the vector loop and restore after. We have RBX, R12, R13, R14, R15, RBP. We can save RDI and RSI in R14 and R15? But they hold A and B. We can push them on stack? That's two pushes per j iteration, too expensive. We can instead not use RDI and RSI for neighbor pointers; use other registers. We have R10, R11, RDX, R8, R9. That's 5 registers. We need 6 neighbor pointers (left, right, i_plus, i_minus, j_plus, j_minus) plus center_ptr (RAX) and dst_ptr (RCX). That's 8 registers. We have RAX, RCX, R10, R11, RDX, R8, R9, RDI, RSI. If we use RDI and RSI for neighbor pointers, we lose base pointers. But we can recompute base pointers after the vector loop? We have the original base_src_i and base_dst_i in RDI and RSI at the start of the j loop. We can save them in two registers that are free during the vector loop. Which registers are free? RBX, R12, R13, R14, R15, RBP. We can use R14 and R15 to temporarily hold base_src_i and base_dst_i during the vector loop. But R14 and R15 hold A and B, which are constant across the whole function. We can save A and B in other registers? They are in R14 and R15. We can push them? No. We can just not use R14 and R15 for anything else; they are already holding A and B. We need base_src_i and base_dst_i only to compute the next j iteration. After the vector loop, we can recompute base_src_i and base_dst_i from A and B? But we have i and j indices. We can recompute base_src_i = A + i*stride_i. That's what we did originally. So we don't need to preserve RDI and RSI across the vector loop! We can recompute them after the vector loop. In fact, we already recompute base_src_i and base_dst_i at the start of each i iteration, and base_src_j and base_dst_j at the start of each j iteration. So we can freely use RDI and RSI inside the vector loop. Great!

    /* So we can use RDI and RSI for two of the neighbor pointers. Let's assign:
       RAX = center_ptr
       RCX = dst_ptr
       R10 = left_ptr
       R11 = right_ptr
       RDX = i_plus_ptr
       R8  = i_minus_ptr
       R9  = j_plus_ptr
       RDI = j_minus_ptr
       RSI = free? We can use RSI for something else or leave it.
       We also need a register for vec_iter counter. We can use RSI for vec_iter? But RSI is used in the loads? We can use RSI for vec_iter. Or we can use RBP? We'll use RSI for vec_iter since it's free during the vector loop (we don't need base_dst_i until after the vector loop). But we need base_dst_i to compute base_dst_j for the next j iteration. We can recompute base_dst_i from B and i. So we can use RSI for vec_iter.

    /* Let's do:
       Before vector loop:
         vec_iter = (n-2) >> 2
         if vec_iter == 0, skip.
         Initialize pointers:
           center_ptr = base_src_j + 8
           dst_ptr = base_dst_j + 8
           left_ptr = center_ptr - 8
           right_ptr = center_ptr + 32
           i_plus_ptr = center_ptr + stride_i
           i_minus_ptr = center_ptr - stride_i
           j_plus_ptr = center_ptr + stride_j
           j_minus_ptr = center_ptr - stride_j
       Then loop vec_iter times:
         load from all pointers
         compute
         store to dst_ptr
         add 32 to all pointers
         decrement vec_iter
       After vector loop, compute end_ptr for scalar loop and process remainder.

    /* We have enough registers. Let's implement this cleanly. We'll push R11 at the start of compute_step to save return address, freeing R11 for right_ptr. We'll also push R10? No, we can use R10 for left_ptr. We'll use RSI for vec_iter. We'll use RDX, R8, R9, RDI for the other pointers. That's 8 pointers: RAX, RCX, R10, R11, RDX, R8, R9, RDI. Perfect.

    /* Let's rewrite compute_step with this plan. We'll also need to compute negative strides for initialization. We can compute them using LEA or NEG. We'll do:
       neg_stride_i = -stride_i
       neg_stride_j = -stride_j
       We can compute these in registers, say R12 and R13 are positive strides. We can use R14? No. We can compute them on the fly when initializing pointers: i_minus_ptr = center_ptr - stride_i. We can do `leaq (%rax,%r12), %r8` for i_plus_ptr, and `leaq -(%rax,%r12), %r8`? Actually `leaq -8(%rax,%r12)` is not valid. We can do `leaq (%rax,%r12), %rdx` for i_plus, and `leaq (%rax,%r12,1), %r8`? No. We can compute i_minus_ptr = center_ptr - stride_i by doing `movq %rax, %r8; subq %r12, %r8`. That's one instruction per pointer initialization. Since we do it once per j iteration, it's fine.

    /* Let's write the new compute_step. We'll keep the same function structure but replace the inner loops.
