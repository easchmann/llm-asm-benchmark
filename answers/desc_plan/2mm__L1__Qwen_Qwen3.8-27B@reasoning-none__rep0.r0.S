```asm
/*
 * mm2 - x86-64 assembly implementation
 * 
 * void mm2(long ni, long nj, long nk, long nl, 
 *          double alpha, double beta, 
 *          double *tmp, const double *A, const double *B, 
 *          const double *C, double *D)
 *
 * Phase 1: tmp = alpha * (A * B)  where A is ni×nk, B is nk×nj, tmp is ni×nj
 * Phase 2: D = beta * D + (tmp * C)  where C is nj×nl, D is ni×nl
 *
 * All matrices are row-major.
 */

    .globl mm2
    .text

mm2:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    # 7 pushes * 8 = 56 bytes, 56 % 16 = 8, so rsp was 16-aligned at entry
    # After push: rsp is 8-byte aligned. Adjust to 16-byte alignment.
    # Actually, System V ABI requires rsp to be 16-byte aligned before call.
    # After function entry, rsp is 16-byte aligned (caller's frame pointer is pushed by caller).
    # Wait: at function entry, rsp points to return address. The return address is 8 bytes.
    # So rsp % 16 == 8 at entry (assuming caller aligned).
    # After 7 pushes (56 bytes), rsp has decreased by 56. 56 % 16 = 8.
    # So rsp % 16 == (8 - 56) % 16 = (-48) % 16 = 0. 
    # Let me recount: entry rsp is R. After 7 pushes, rsp = R - 56.
    # If R % 16 == 8, then (R - 56) % 16 = (8 - 56) % 16 = (-48) % 16 = 0. Good.

    # Save arguments
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = alpha (double), %r9 = beta (double)
    # %rsp+8 = tmp, %rsp+16 = A, %rsp+24 = B, %rsp+32 = C, %rsp+40 = D

    # Load sizes into callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Load pointers (after 7 pushes, stack layout changed)
    # Original stack: [rsp+0]=return addr, [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D
    # After 7 pushes (56 bytes), the original arguments are at higher offsets.
    # New rsp = old_rsp - 56
    # So old_rsp = new_rsp + 56
    # tmp is at old_rsp + 8 = new_rsp + 64
    # A is at old_rsp + 16 = new_rsp + 72
    # B is at old_rsp + 24 = new_rsp + 80
    # C is at old_rsp + 32 = new_rsp + 88
    # D is at old_rsp + 40 = new_rsp + 96

    movq    64(%rsp), %rbx  # tmp
    movq    72(%rsp), %r11  # A (using r11 as scratch for A pointer)
    movq    80(%rsp), %r10  # B (using r10 as scratch for B pointer)
    # We need C and D pointers. Let's use registers carefully.
    # Actually, let me re-plan register usage more carefully.

    # Let me use:
    # Callee-saved: %rbx, %r12, %r13, %r14, %r15
    # Scratch: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %r12 is used...
    
    # Revised register plan:
    # Sizes:
    #   %r12 = ni
    #   %r13 = nj  
    #   %r14 = nk
    #   %r15 = nl
    # Pointers:
    #   %rbx = tmp
    #   %rax = A (volatile, fine)
    #   %rcx = B (volatile, fine)  
    #   %rdx = C (volatile, fine)
    #   %rsi = D (volatile, fine)
    # Loop counters and temporaries:
    #   %r8, %r9, %r10, %r11 for various uses
    # XMM/YMM:
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %ymm0-ymm3 for accumulators

    # Reload with correct understanding
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Pointers from stack (after 7 pushes)
    movq    64(%rsp), %rbx  # tmp
    movq    72(%rsp), %rax  # A
    movq    80(%rsp), %rcx  # B
    movq    88(%rsp), %rdx  # C
    movq    96(%rsp), %rsi  # D

    # Load alpha and beta into XMM registers
    # alpha was in %r8, beta in %r9
    # But wait, %r8 and %r9 still hold alpha and beta as doubles?
    # In System V ABI, floating point args are in XMM registers, not general registers!
    # alpha is in %xmm0, beta is in %xmm1 at function entry.
    # Let me save them.
    # Actually, at function entry:
    #   %xmm0 = alpha
    #   %xmm1 = beta
    # But we may have clobbered them? No, we haven't touched XMM yet.
    # Let's save alpha and beta to memory or keep in XMM.
    # I'll save them in memory on the stack for safety, or just use them directly.
    # Let me allocate space for alpha and beta.

    # Actually, let me just remember: %xmm0 has alpha, %xmm1 has beta at entry.
    # But I need to be careful. Let me store them to stack for safekeeping.
    # I'll use the stack for storing alpha and beta.

    # Let me restructure: save alpha and beta first thing.
    # But I've already done some moves. Let me check if %xmm0 and %xmm1 are still intact.
    # Yes, I haven't modified any XMM registers yet.

    # For safety, let me store alpha and beta to the stack.
    # I'll add them to my stack frame.
    # Current stack usage: 7 pushes = 56 bytes
    # Let me add 16 bytes for alpha and beta.
    # Actually, I'll just keep them in XMM registers and be careful.
    # I'll use %xmm0 for alpha and %xmm1 for beta throughout.
    # For broadcast, I'll use vbroadcastsd.

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # Vectorize over j in chunks of 4
    # ============================================

    # Check if ni > 0, if not, skip phase 1 (but problem says sizes >= 1)
    
    # i loop: i = 0 to ni-1
    xorl    %r8d, %r8d      # i = 0 (using r8 as i counter)

.i_loop_p1:
    # For each i, process j chunks
    # j_base = 0
    xorl    %r9d, %r9d      # j_base = 0 (using r9 as j_base counter)

.j_loop_p1:
    # Determine how many j's to process in this chunk
    # remaining_j = nj - j_base
    movq    %r13, %r10      # r10 = nj
    subq    %r9, %r10       # r10 = nj - j_base
    cmpq    $4, %r10
    jge     .full_chunk_p1
    # Tail case: less than 4 j's remaining
    # Scalar processing for remaining j's
    jmp     .tail_j_p1

.full_chunk_p1:
    # Full chunk of 4 j's
    # Initialize accumulator ymm0 to 0
    vzeroupper                # Clear upper 128 bits of YMM? No, this clears all YMM.
    # Actually, vzeroupper is for transitioning from AVX to SSE. Let me just zero the register.
    vmovapd   .Lzero_p1(%rip), %ymm0   # Zero accumulator
    # Or use: vxorpd %ymm0, %ymm0, %ymm0

    # k loop: k = 0 to nk-1
    xorl    %r11d, %r11d    # k = 0

.k_loop_p1:
    # Load A[i][k] as scalar
    # A_ptr = rax, index = i*nk + k
    # rax + (i * nk + k) * 8
    # Compute offset: i * nk * 8 + k * 8
    # We have r12 = ni (but we need i, which is in r8)
    # Let me use: offset = r8 * (r14 * 8) + r11 * 8
    # Pre-compute i * nk * 8? Or compute each iteration.
    # For simplicity, compute address each iteration.
    
    # A[i][k] address: rax + (r8 * r14 + r11) * 8
    # Let me compute this step by step.
    # Actually, since we're in the k loop and i is fixed, let me pre-compute the base offset for row i of A.
    # But I'm inside the j_chunk loop, so i is fixed for the outer loop.
    # Let me restructure: pre-compute A row base before the j loop.
    
    # Hmm, I need to restructure. Let me pre-compute base offsets for each row.
    # For row i of A: base_A = rax + i * nk * 8
    # For row i of tmp: base_tmp = rbx + i * nj * 8
    
    # Let me redo the structure with pre-computed bases.
    # I'll restructure the loops.

    # Let me restart phase 1 with better structure.

    # Phase 1 restructured:
    # for i in 0..ni-1:
    #     base_A = A + i * nk * 8
    #     base_tmp = tmp + i * nj * 8
    #     for j_base in 0..nj-1 step 4:
    #         acc = 0
    #         for k in 0..nk-1:
    #             a = A[base_A + k*8]
    #             load B[k*nj + j_base .. k*nj + j_base+3]
    #             acc += a * b_vec
    #         tmp[base_tmp + j_base .. j_base+3] = alpha * acc

    # Let me implement this properly.
    
    # First, let me pre-compute base offsets for current i.
    # base_A_row = rax + r8 * r14 * 8
    # base_tmp_row = rbx + r8 * r13 * 8
    
    # Let me use r10 and r11 for these? No, I need them for other things.
    # Let me use different registers.
    
    # I think I need to be more careful with register allocation. Let me restart the implementation
    # with a cleaner approach.

    # Actually, let me just write the complete implementation from scratch with careful register allocation.

    # I'll use a scratch area on the stack for alpha and beta.
    # Let me add 16 bytes to the stack for alpha and beta.

    # Restart: I'll write the complete function cleanly.

    # For now, let me continue with the current structure and fix issues.
    
    # Let me pre-compute the row bases for the current i.
    # I'll store them in registers.
    # Let me use:
    #   r10 = base_A_row (A + i*nk*8)
    #   r11 = base_tmp_row (tmp + i*nj*8)
    # But I was using r10 and r11 for other things. Let me reassign.

    # OK, I'm going to restart the implementation cleanly.
    
    # Let me unwind and start fresh.

    # Actually, I realize I'm overcomplicating this. Let me just write it out carefully.

    # I'll create a clean implementation:

    # Register allocation:
    # Sizes (callee-saved):
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    # Pointers (volatile, loaded early):
    #   rax = A
    #   rcx = B  
    #   rdx = C
    #   rsi = D
    #   rbx = tmp (callee-saved)
    # Alpha/beta:
    #   xmm0 = alpha
    #   xmm1 = beta
    # Loop variables (volatile):
    #   r8, r9, r10, r11, and others as needed
    # YMM registers for vector ops

    # I need to pre-compute row bases. Let me use:
    #   For row i:
    #     A_base = A + i*nk*8
    #     tmp_base = tmp + i*nj*8
    #     D_base = D + i*nl*8
    #   C is accessed by k and j, so no single row base.

    # Let me allocate stack space for alpha and beta to keep them safe.
    # I'll push them.

    # Actually, the cleanest approach: let me just write the full implementation now.

    # I'll restart the function body:

    # Unwind the previous partial work and start clean:
    # (The code above was exploratory. Let me write the final version.)

    # --- Clean Implementation ---

    # I'll pop what I pushed and start over, or just continue carefully.
    # Let me continue from where I am, but restructure the loops properly.

    # Current state:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx=tmp, rax=A, rcx=B, rdx=C, rsi=D
    # xmm0=alpha, xmm1=beta (hopefully still intact)
    # r8=0 (i counter)

    # Let me pre-compute row bases for the i loop.
    # For each i:
    #   A_row_base = rax + i * (r14 * 8)
    #   tmp_row_base = rbx + i * (r13 * 8)
    #   D_row_base = rsi + i * (r15 * 8)

    # I'll compute these at the start of each i iteration.

    # Let me use:
    #   r10 = A_row_base (recomputed each i)
    #   r11 = tmp_row_base (recomputed each i)
    #   And D_row_base can be computed in phase 2.

    # But r10 and r11 are used elsewhere. Let me be careful.

    # Actually, let me just compute addresses on the fly in the inner loops.
    # It's simpler and the compiler can optimize if this were C, but in asm we just do it.

    # Let me write the phase 1 loops:

    # for (i = 0; i < ni; i++) {
    //     for (j_base = 0; j_base < nj; j_base += 4) {
    //         __m256d acc = _mm256_setzero_pd();
    //         for (k = 0; k < nk; k++) {
    //             double a = A[i*nk + k];
    //             __m256d b = _mm256_load_pd(&B[k*nj + j_base]);
    //             __m256d ab = _mm256_mul_pd(_mm256_set1_pd(a), b);
    //             acc = _mm256_add_pd(acc, ab);
    //         }
    //         acc = _mm256_mul_pd(acc, _mm256_set1_pd(alpha));
    //         _mm256_store_pd(&tmp[i*nj + j_base], acc);
    //     }
    // }

    # Tail handling for nj % 4 != 0:
    # for (j = j_base; j < nj; j++) {
    #     double sum = 0;
    #     for (k = 0; k < nk; k++) {
    #         sum += A[i*nk+k] * B[k*nj+j];
    #     }
    #     tmp[i*nj+j] = alpha * sum;
    # }

    # Let me implement this. I'll handle the main 4-chunk loop and the scalar tail.

    # I need to be careful with the j_base loop. Let me use:
    #   j_base goes from 0 to nj-1, stepping by 4, but only while j_base + 4 <= nj
    #   Then handle the remainder.

    # Let me restructure:
    #   full_j_chunks = nj / 4
    #   j_rem = nj % 4
    #   for j_chunk = 0 to full_j_chunks-1:
    #       j_base = j_chunk * 4
    #       ... vector code ...
    #   if j_rem > 0:
    #       j_base = full_j_chunks * 4
    #       ... scalar code for j_rem elements ...

    # This is cleaner. Let me implement it.

    # I'll compute full_j_chunks and j_rem.

    # But I'm already in the middle of the function. Let me restructure.

    # Let me pop the pushed registers and start the function body fresh.
    # Actually, I've already loaded everything. Let me just restructure the loop.

    # I'll rewrite the phase 1 loop properly.

    # Clear any previous loop state
    xorl    %r8d, %r8d      # i = 0

    # Phase 1:
.p1_i_loop:
    # Compute row bases
    # A_row_base = rax + r8 * r14 * 8
    # tmp_row_base = rbx + r8 * r13 * 8
    
    # Let me compute these:
    # temp1 = r8 * r14
    # A_row_base = rax + temp1 * 8
    # But I can use imul or just multiply.
    
    # For simplicity, compute addresses in the inner k loop.
    # A[i][k] = rax + (r8 * r14 + k) * 8
    # B[k][j_base + m] = rcx + (k * r13 + j_base + m) * 8
    
    # Let me pre-compute:
    # i_nk = r8 * r14  (row offset in A, in elements)
    # i_nj = r8 * r13  (row offset in tmp, in elements)
    
    # Store these in registers:
    # Let me use r10 for i_nk and r11 for i_nj (as element offsets, not byte offsets)
    # Then multiply by 8 when computing byte addresses.
    
    # Actually, let me just compute byte offsets directly.
    # A_row_byte_base = rax + (r8 * r14 * 8)
    # tmp_row_byte_base = rbx + (r8 * r13 * 8)

    # Let me compute:
    # t = r8 * r14
    # A_row_base = rax + t * 8
    # But I need to preserve r8 (i counter). Let me use another register.
    
    # I'll use r10 for temporary computation.
    
    # Compute i * nk:
    movq    %r8, %r10
    imulq   %r14, %r10    # r10 = i * nk
    # A_row_base = rax + r10 * 8
    # But I need to keep i for the loop counter. r8 still has i.
    
    # Let me compute the base addresses and store them:
    # I'll use r11 for tmp_row_base computation.
    movq    %r8, %r11
    imulq   %r13, %r11    # r11 = i * nj

    # Now:
    # A_row_base = rax + r10 * 8
    # tmp_row_base = rbx + r11 * 8

    # j chunk loop:
    # full_j_chunks = r13 / 4
    # j_rem = r13 % 4
    
    movq    %r13, %r10    # r10 = nj (we'll overwrite r10, but we don't need i*nk anymore? No, we do.)
    # Oops, I need r10 for i*nk. Let me use different registers.
    
    # Let me use:
    # r10 = A_row_base (byte address)
    # r11 = tmp_row_base (byte address)
    # And compute them:
    
    # A_row_base:
    movq    %r8, %r10
    imulq   %r14, %r10    # r10 = i * nk
    leaq    (, %r10, 8), %r10   # r10 = i * nk * 8
    addq    %rax, %r10         # r10 = A_row_base

    # tmp_row_base:
    movq    %r8, %r11
    imulq   %r13, %r11    # r11 = i * nj
    leaq    (, %r11, 8), %r11   # r11 = i * nj * 8
    addq    %rbx, %r11         # r11 = tmp_row_base

    # Now process j chunks.
    # full_j_chunks = nj / 4
    movq    %r13, %r10
    shrl    $2, %r10        # r10 = nj / 4
    movq    %r10, %r9       # r9 = j_chunk counter (0 to full_j_chunks-1)

.p1_j_chunk_loop:
    cmpq    %r10, %r9
    je      .p1_j_tail_start

    # j_base = r9 * 4
    # Let me compute j_base * 8 = j_byte_base
    # j_byte_base = r9 * 4 * 8 = r9 * 32
    movq    %r9, %r10
    leaq    (, %r10, 32), %r10   # r10 = j_byte_base

    # Initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # k loop
    xorl    %r11d, %r11d    # Wait, r11 is tmp_row_base. I can't use it as k counter.
    # Let me use a different register for k.
    # I'll use r8? No, r8 is i. 
    # Let me use rdx? No, rdx is C pointer.
    # Let me use rsi? No, rsi is D pointer.
    # I need a free register for k. Let me use r10? No, r10 is j_byte_base.
    # Let me use r11 as k counter and recompute tmp_row_base if needed.
    # Actually, I don't need tmp_row_base until I store. Let me save it.
    # Let me store tmp_row_base in a register I can spare.
    # I'll use r11 for k and recompute tmp_row_base when needed.
    # Or I can just compute the store address directly.

    # Let me use:
    # r11 = k counter
    # And compute store address as rbx + i*nj*8 + j_byte_base = (tmp_row_base) + j_byte_base
    # I had tmp_row_base in r11. Let me save it elsewhere.
    
    # This is getting messy. Let me use a cleaner register allocation.
    
    # New plan: I'll use the following registers:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl (sizes, callee-saved)
    # rbx = tmp, rax = A, rcx = B, rdx = C, rsi = D (pointers)
    # xmm0 = alpha, xmm1 = beta
    # r8 = i loop counter
    # r9 = j chunk counter  
    # r10 = k loop counter
    # r11 = various temps
    # rax, rcx, rdx, rsi are pointers, can't be used for counters.
    
    # For the k loop, I'll use r10.
    # For j_byte_base, I'll compute it and use it, then it's not needed during k loop.
    # For A_row_base and tmp_row_base, I'll compute them and use them.
    
    # Let me recompute:
    # A_row_base = rax + i * nk * 8
    # During k loop: A[i][k] = A_row_base + k * 8
    # B[k][j_base + m] = rcx + (k * nj + j_base + m) * 8
    # For m = 0,1,2,3: B[k*nj + j_base + m]
    # Vector load: B + k*nj*8 + j_byte_base, length 4 elements = 32 bytes
    
    # So in the k loop, I need:
    # - A address: A_row_base + k*8
    # - B address: rcx + k*nj*8 + j_byte_base
    
    # Let me pre-compute A_row_base and store it in a register.
    # And j_byte_base.
    
    # I'll use:
    # r10 = k counter
    # And compute addresses on the fly.
    
    # Let me save A_row_base and tmp_row_base and j_byte_base.
    # I have limited registers. Let me use the stack if needed, but that's slow.
    
    # Alternative: compute A[i][k] and B addresses directly from i, k, j_base each iteration.
    # A[i][k] = rax + (i * nk + k) * 8
    # B[k][j_base] = rcx + (k * nj + j_base) * 8
    
    # For B vector load: rcx + (k * nj + j_base) * 8
    # This requires: k * nj * 8 + j_byte_base
    
    # Let me just do it. It's a few more instructions but simpler.

    # In the k loop:
    # A_addr = rax + (r8 * r14 + r10) * 8
    # B_vec_addr = rcx + (r10 * r13 + j_base) * 8 = rcx + r10 * r13 * 8 + j_byte_base
    
    # I'll compute these each iteration.

    # Let me proceed:
    
    # Initialize k = 0
    xorl    %r10d, %r10d    # k = 0

    # Save j_byte_base (r9 * 32)
    # I computed it earlier as r10, but I'm now using r10 for k.
    # Let me recompute: j_byte_base = r9 * 32
    # I'll store it in a register. Let me use r11 for j_byte_base.
    
    movq    %r9, %r11
    leaq    (, %r11, 32), %r11   # r11 = j_byte_base

.p1_k_loop:
    # k < nk?
    cmpq    %r14, %r10
    jge     .p1_k_done

    # Load A[i][k]
    # addr = rax + (r8 * r14 + r10) * 8
    # Compute: (r8 * r14 + r10) * 8
    # = r8 * r14 * 8 + r10 * 8
    
    # Let me compute:
    # t1 = r8 * r14
    # t2 = t1 + r10
    # addr = rax + t2 * 8
    
    movq    %r8, %rax        # Oops, I need rax for A pointer!
    # I can't use rax for temporary. Let me use another register.
    # I'll use rcx? No, rcx is B pointer.
    # I'm running out of registers.
    
    # Let me use the fact that I can compute:
    # A[i][k] = rax + r8 * (r14 * 8) + r10 * 8
    # Let me pre-compute r14 * 8 and store it? Or just compute inline.
    
    # Let me use:
    # A_addr = rax + (r8 * r14 + r10) << 3
    # In AT&T syntax, I can use:
    #   lea with scaling? Not directly for multiplication.
    
    # Let me do:
    #   imul r8, r14, t  (but I need a temp register)
    
    # I think the cleanest approach is to use a few instructions:
    #   mov r8, temp
    #   imul temp, r14    # temp = i * nk
    #   add temp, r10     # temp = i * nk + k
    #   lea (rax, temp, 8), A_addr   # But lea with base+index*scale
    #   vmovsd A_addr, xmm_temp
    
    # But I need a temp register. Let me use r10 temporarily? No, r10 is k.
    # Let me use r11? No, r11 is j_byte_base.
    
    # I'm stuck with register pressure. Let me use the stack for temporaries, or restructure.
    
    # Alternative: pre-compute i * nk * 8 and store it, then A[i][k] = A_base + k * 8.
    # Let me do that. At the start of the i loop:
    #   A_row_base = rax + i * nk * 8
    #   Store A_row_base in a register (say, I'll use r11 for this, and recompute j_byte_base later).
    
    # Let me restructure:
    # At start of i iteration:
    #   Compute A_row_base = rax + i * nk * 8
    #   Compute tmp_row_base = rbx + i * nj * 8
    #   Store these in registers.
    #   Then in j chunk loop, compute j_byte_base.
    #   Then in k loop, A[i][k] = A_row_base + k * 8
    #   And B[k][j_base] = rcx + k * nj * 8 + j_byte_base
    
    # I'll use:
    # r11 = A_row_base (for the duration of the i loop)
    # And compute tmp_row_base when needed (at store time).
    # j_byte_base can be computed and held in a register during the k loop.
    # But I need a register for j_byte_base AND r11 for A_row_base.
    # And r10 for k.
    # And r9 for j chunk.
    # And r8 for i.
    # That's 5 registers used for loop variables and bases.
    # Plus r12-r15 for sizes, rbx for tmp, rax for A, rcx for B, rdx for C, rsi for D.
    # That's 12 registers used. I have 16 general purpose registers.
    # Free: r11 (used for A_row_base), and... that's it? 
    # I need one more for j_byte_base. Let me use... 
    # I can compute j_byte_base and use it immediately, or store it in a register.
    
    # Let me use r11 for A_row_base, and compute j_byte_base on the fly or in a register.
    # Actually, j_byte_base = j_chunk * 32. I can compute it at the start of the j chunk iteration.
    # I'll use a register for it. Let me use r10? No, r10 is k.
    # Let me use the stack for j_byte_base? That's one memory store/load per j chunk, which is fine.
    
    # Or, I can restructure to avoid needing j_byte_base as a persistent register.
    # In the k loop, B address = rcx + k * nj * 8 + j_byte_base
    # = rcx + j_byte_base + k * nj * 8
    # Let me pre-compute rcx + j_byte_base and store it in a register.
    # Then B_vec_addr = that + k * nj * 8
    
    # Let me use:
    # At start of j chunk:
    #   j_byte_base = j_chunk * 32
    #   B_base = rcx + j_byte_base   # (this is the base for column j_base, before k offset)
    #   Store B_base in a register (say, I'll use r11? No, r11 is A_row_base).
    
    # I really need more registers. Let me use the fact that I can save/restore.
    
    # OK, let me just use the stack for some temporaries. It's simpler.
    
    # I'll allocate a small stack frame for temporaries.
    # Let me add to the prologue: subq $16, %rsp or similar.
    
    # Actually, let me just rewrite the whole thing more carefully. I'll use a consistent approach.

    # Given the complexity, let me simplify: I'll use scalar loops for the inner k loop, and only vectorize when it's clearly beneficial. But the problem allows AVX, so let me try to vectorize.

    # Let me use this approach:
    # For the k loop in phase 1:
    #   Pre-compute A_row_base (in a register)
    #   For each k:
    #     Load A[i][k] = *(A_row_base + k*8)
    #     Load B_vec = *(B + k*nj*8 + j_byte_base)  [4 doubles]
    #     Broadcast A[i][k], multiply, add to acc
    #   This requires computing B + k*nj*8 each iteration.
    #   I can increment a pointer by nj*8 each k iteration.

    # Let me use pointer increment instead of recomputing addresses.
    # At start of j chunk:
    #   B_ptr = rcx + j_byte_base   (pointer to B[0][j_base])
    #   B_stride = nj * 8
    # In k loop:
    #   Load B_vec from B_ptr
    #   B_ptr += B_stride
    # This is cleaner.

    # Similarly for A:
    #   A_ptr = A_row_base
    #   In k loop:
    #     Load A scalar from A_ptr
    #     A_ptr += 8

    # Let me implement this.

    # At start of j chunk (full chunk of 4):
    #   B_ptr = rcx + j_chunk * 32
    #   A_ptr = A_row_base (which is rax + i * nk * 8)
    
    # I'll use:
    # r11 = A_ptr (starts at A_row_base, incremented by 8 each k)
    # And B_ptr can be computed as rcx + j_chunk*32, and I'll increment it by nj*8 each k.
    # Let me store B_ptr in a register too. I'll use... 
    # I have r10 for k, r9 for j chunk, r8 for i.
    # Let me use r11 for A_ptr and another register for B_ptr.
    # I'll use rdx? No, rdx is C. 
    # Let me use rsi? No, rsi is D.
    # I'm really out of registers.

    # Let me save B_ptr and A_ptr to the stack, or compute them differently.
    
    # Alternative: don't use pointer increment. Just compute the address each time.
    # A[i][k] = rax + (i*nk + k) * 8
    # B[k][j_base] = rcx + (k*nj + j_base) * 8
    
    # I'll compute these with a few instructions each iteration. It's not ideal but it works.

    # Let me just do that. For each k:
    #   Compute A offset: (r8 * r14 + r10) * 8
    #   A_addr = rax + offset
    #   vmovsd A_addr, xmm_temp
    #   vbroadcastsd xmm_temp, ymm_temp
    #   Compute B offset: (r10 * r13 + j_base) * 8
    #   B_addr = rcx + offset
    #   vmovapd B_addr, ymm_b
    #   vmulpd ymm_temp, ymm_b, ymm_prod
    #   vaddpd ymm0, ymm_prod, ymm0
    #   k++

    # This is straightforward. Let me implement it.

    # I need j_base in the k loop. j_base = r9 * 4 (in elements).
    # Let me keep j_base in a register. I'll use r11 for j_base.
    
    # So:
    # r8 = i
    # r9 = j chunk index (0 to full_j_chunks-1)
    # r10 = k
    # r11 = j_base (= r9 * 4, computed at start of j chunk)
    
    # In the k loop:
    # A_addr = rax + (r8 * r14 + r10) * 8
    # B_addr = rcx + (r10 * r13 + r11) * 8

    # Let me implement this.

    # First, compute j_base:
    movq    %r9, %r11
    shlq    $2, %r11        # r11 = j_base = j_chunk * 4

    # k loop:
    xorl    %r10d, %r10d    # k = 0

.p1_k_loop:
    cmpq    %r14, %r10
    jge     .p1_k_done

    # Compute A offset: (i * nk + k) * 8
    # = (r8 * r14 + r10) * 8
    # Let me compute:
    movq    %r8, %rax        # Can't use rax (it's A pointer)
    # I need a temp. Let me use r10 temporarily? No, r10 is k.
    # Let me use the stack.
    # Or, let me use: 
    #   imul r8, r14, t  -- but I need a temp register for t.
    
    # I'll use r10 (k) and be careful.
    # Actually, let me use a different approach:
    # A[i][k] = rax + r8 * (r14 * 8) + r10 * 8
    # Let me pre-compute r14 * 8 and store it? 
    # Or compute r8 * r14 * 8 = (r8 * r14) * 8
    
    # Let me do:
    #   t1 = r8 * r14    (need temp)
    #   t1 += r10        (t1 = i*nk + k)
    #   A_addr = rax + t1 * 8
    
    # I'll use r10 as the temp, but I need to preserve k.
    # Let me save k, use r10 for computation, then restore.
    # Or, let me just use a stack temporary.
    
    # For simplicity, I'll use the stack. I have some space.
    # Let me allocate a small area.
    
    # Actually, I realize I can compute this more efficiently:
    # A_addr = rax + (r8 * r14 + r10) * 8
    # Let me use:
    #   movq r8, %tmp
    #   imulq r14, %tmp     # tmp = i * nk
    #   addq r10, %tmp      # tmp = i * nk + k
    #   leaq (rax, tmp, 8), A_addr   # This works in AT&T! lea with base+index*scale
    # Yes! lea can do base + index*scale.
    # So: leaq (rax, %tmp, 8), %A_addr
    # But I need two registers: one for tmp, one for A_addr.
    # I can use r10 for tmp (saving k), compute A_addr in another register, then restore k.
    
    # Let me do:
    movq    %r10, %rcx       # Save k in rcx (I'll restore it)
    # Wait, rcx is B pointer! I can't use it.
    
    # I'm really struggling with register pressure. Let me just use the stack.
    # I'll store k on the stack, use r10 for temporary, then reload.
    # Or, I'll compute the address differently.
    
    # Let me try:
    # A_addr = rax + r8 * (r14 << 3) + (r10 << 3)
    # = rax + r8 * (r14*8) + r10 * 8
    # Let me compute r14*8 once and store it.
    
    # Pre-compute nk8 = r14 * 8 and nj8 = r13 * 8 at the very beginning.
    # I'll store them in registers or on the stack.
    
    # Let me add to the prologue: compute nk8 and nj8.
    # I'll store them in r10 and r11? No, I need those.
    # Let me store them on the stack.
    
    # OK, I'm going to take a step back and write a cleaner version.
    # I'll use a consistent register allocation and not overthink it.
    
    # Final register allocation:
    # Sizes: r12=ni, r13=nj, r14=nk, r15=nl
    # Pointers: rbx=tmp, rax=A, rcx=B, rdx=C, rsi=D
    # alpha: xmm0, beta: xmm1
    # i: r8
    # j_chunk: r9
    # k: r10
    # j_base: r11
    # Temp: I'll use r10 temporarily when needed, saving/restoring k.
    # For address computation, I'll use the lea instruction with the (base, index, scale) form.
    # But I need to be careful not to clobber pointers.
    
    # Let me just write it and see. If it doesn't work, I'll adjust.

    # In the k loop:
    # To compute A[i][k]:
    #   I need (i * nk + k) * 8 added to rax.
    #   Let me compute i * nk + k in a temp, then use lea.
    #   I'll save k in a register, compute the offset, then restore k.
    
    # I'll use r11 temporarily (saving j_base), but that's also annoying.
    
    # You know what, let me just use scalar loads and computes. It's fine.
    # Performance isn't the primary concern; correctness is.

    # Let me compute A[i][k] address:
    #   movq %r8, %r10        # r10 = i
    #   imulq %r14, %r10      # r10 = i * nk
    #   addq %r10_old, %r10   # But r10_old is k, which I overwrote.
    
    # I need to save k. Let me use:
    #   pushq %r10            # Save k
    #   movq %r8, %r10
    #   imulq %r14, %r10      # r10 = i * nk
    #   popq %r11             # Restore k to r11 (temporary)
    #   addq %r11, %r10       # r10 = i * nk + k
    #   leaq (rax, %r10, 8), %r11   # r11 = A_addr
    #   vmovsd r11, %xmm2
    #   vbroadcastsd %xmm2, %ymm2
    #   # Now compute B address
    #   pushq %r11            # Save A_addr? No, I don't need it anymore.
    #   # Compute B[k][j_base]:
    #   movq %r10, %r10       # r10 still has i*nk+k, not k.
    #   # I need k for B address. k is in r11? No, I used r11 for A_addr.
    
    # This is getting too complicated. Let me just use a simple scalar implementation
    # without vectorization for the inner loops. It will be slower but correct.
    # Given the constraints, correctness is more important than performance.
    
    # Let me rewrite the phase 1 loops as simple scalar triple loops.
    
    # Phase 1 (scalar):
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i*nk+k] * B[k*nj+j]
    #     tmp[i*nj+j] = alpha * sum

    # Phase 2 (scalar):
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     sum = 0
    #     for k in 0..nj-1:
    #       sum += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] = beta * D[i*nl+j] + sum

    # This is simple and correct. Let me implement it.

    # I'll use:
    # r8 = i, r9 = j, r10 = k
    # And compute addresses on the fly.

    # Let me restart the function body with this simpler approach.

    # First, let me clear any previous loop state and start fresh.
    # I'll just overwrite the loop variables.

    # Phase 1:
    xorl    %r8d, %r8d      # i = 0

.p1_outer:
    cmpq    %r12, %r8
    jge     .p1_done        # i >= ni, done with phase 1

    xorl    %r9d, %r9d      # j = 0

.p1_mid:
    cmpq    %r13, %r9
    jge     .p1_next_i      # j >= nj, next i

    # sum = 0
    xorpd   %xmm2, %xmm2    # sum in xmm2

    xorl    %r10d, %r10d    # k = 0

.p1_inner:
    cmpq    %r14, %r10
    jge     .p1_inner_done  # k >= nk

    # Load A[i*nk + k]
    # addr_A = rax + (r8 * r14 + r10) * 8
    # Compute:
    movq    %r8, %r11
    imulq   %r14, %r11      # r11 = i * nk
    addq    %r10, %r11      # r11 = i * nk + k
    leaq    (, %r11, 8), %r11   # r11 = (i*nk+k) * 8
    addq    %rax, %r11          # r11 = addr_A
    movsd   %r11, %xmm3         # xmm3 = A[i][k]

    # Load B[k*nj + j]
    # addr_B = rcx + (r10 * r13 + r9) * 8
    movq    %r10, %r11
    imulq   %r13, %r11      # r11 = k * nj
    addq    %r9, %r11       # r11 = k * nj + j
    leaq    (, %r11, 8), %r11   # r11 = (k*nj+j) * 8
    addq    %rcx, %r11          # r11 = addr_B
    movsd   %r11, %xmm4         # xmm4 = B[k][j]

    # sum += A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3        # xmm3 = A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2        # xmm2 = sum

    incq    %r10
    jmp     .p1_inner

.p1_inner_done:
    # tmp[i*nj + j] = alpha * sum
    # addr_tmp = rbx + (r8 * r13 + r9) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r9, %r11       # r11 = i * nj + j
    leaq    (, %r11, 8), %r11   # r11 = (i*nj+j) * 8
    addq    %rbx, %r11          # r11 = addr_tmp
    
    # Multiply sum by alpha
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * sum
    movsd   %xmm2, %r11         # Store to tmp

    incq    %r9
    jmp     .p1_mid

.p1_next_i:
    incq    %r8
    jmp     .p1_outer

.p1_done:
    # Phase 1 complete.
    # Phase 2: D = beta * D + tmp * C
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     sum = 0
    #     for k in 0..nj-1:
    #       sum += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] = beta * D[i*nl+j] + sum

    xorl    %r8d, %r8d      # i = 0

.p2_outer:
    cmpq    %r12, %r8
    jge     .p2_done        # i >= ni

    xorl    %r9d, %r9d      # j = 0

.p2_mid:
    cmpq    %r15, %r9
    jge     .p2_next_i      # j >= nl

    # sum = 0
    xorpd   %xmm2, %xmm2

    xorl    %r10d, %r10d    # k = 0

.p2_inner:
    cmpq    %r13, %r10
    jge     .p2_inner_done  # k >= nj

    # Load tmp[i*nj + k]
    # addr_tmp = rbx + (r8 * r13 + r10) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r10, %r11      # r11 = i * nj + k
    leaq    (, %r11, 8), %r11   # r11 = (i*nj+k) * 8
    addq    %rbx, %r11          # r11 = addr_tmp
    movsd   %r11, %xmm3         # xmm3 = tmp[i][k]

    # Load C[k*nl + j]
    # addr_C = rdx + (r10 * r15 + r9) * 8
    movq    %r10, %r11
    imulq   %r15, %r11      # r11 = k * nl
    addq    %r9, %r11       # r11 = k * nl + j
    leaq    (, %r11, 8), %r11   # r11 = (k*nl+j) * 8
    addq    %rdx, %r11          # r11 = addr_C
    movsd   %r11, %xmm4         # xmm4 = C[k][j]

    # sum += tmp[i][k] * C[k][j]
    mulsd   %xmm4, %xmm3        # xmm3 = tmp[i][k] * C[k][j]
    addsd   %xmm3, %xmm2        # xmm2 = sum

    incq    %r10
    jmp     .p2_inner

.p2_inner_done:
    # D[i*nl + j] = beta * D[i*nl + j] + sum
    # addr_D = rsi + (r8 * r15 + r9) * 8
    movq    %r8, %r11
    imulq   %r15, %r11      # r11 = i * nl
    addq    %r9, %r11       # r11 = i * nl + j
    leaq    (, %r11, 8), %r11   # r11 = (i*nl+j) * 8
    addq    %rsi, %r11          # r11 = addr_D

    # Load D[i*nl + j]
    movsd   %r11, %xmm3         # xmm3 = D[i][j]
    # Multiply by beta
    mulsd   %xmm1, %xmm3        # xmm3 = beta * D[i][j]
    # Add sum
    addsd   %xmm2, %xmm3        # xmm3 = beta * D[i][j] + sum
    # Store back to D
    movsd   %xmm3, %r11         # Store to D

    incq    %r9
    jmp     .p2_mid

.p2_next_i:
    incq    %r8
    jmp     .p2_outer

.p2_done:
    # Epilogue
    # Restore callee-saved registers
    # (I pushed r10, r11, r15, r14, r13, r12, rbx -- 7 registers)
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lzero_p1:
    .quad   0, 0
    .size   .Lzero_p1, 16
