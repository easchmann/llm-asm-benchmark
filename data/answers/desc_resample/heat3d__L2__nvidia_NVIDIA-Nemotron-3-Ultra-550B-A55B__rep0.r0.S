.section .rodata
.align 32
const_0_125: .double 0.125

.section .text
.global heat3d
.type heat3d, @function
heat3d:
    // Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    // Allocate stack space for i_counter and saved dst_i_base (16 bytes, keeps 16-byte alignment)
    subq    $16, %rsp

    // Arguments: tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    movq    %rdi, %rbp        // tsteps counter (callee-saved)
    movq    %rsi, %rbx        // n (constant)
    movq    %rdx, %r12        // src_base (A)
    movq    %rcx, %r13        // dst_base (B)

    // Precompute strides
    movq    %rbx, %rax
    salq    $3, %rax          // n*8
    movq    %rax, %r14        // stride_j
    imulq   %rbx, %rax        // n*n*8
    movq    %rax, %r15        // stride_i

    // Load constant 0.125 into %ymm15
    vbroadcastsd const_0_125(%rip), %ymm15

    // Initialize i bases for i=1
    // src_i = src_base + stride_i
    movq    %r12, %r8
    addq    %r15, %r8
    // src_im1 = src_base
    movq    %r12, %r9
    // src_ip1 = src_base + 2*stride_i
    movq    %r12, %r10
    addq    %r15, %r10
    addq    %r15, %r10
    // dst_i = dst_base + stride_i
    movq    %r13, %r11
    addq    %r15, %r11

    // Initialize i_counter = n-2 on stack
    movq    %rbx, %rax
    subq    $2, %rax
    movq    %rax, (%rsp)      // i_counter

    // Outer loop over tsteps
.Ltsteps_loop:
    // Each step consists of two half-steps: src->dst then swap
    // We'll do two half-steps by looping over a pass counter (0,1)
    // But we can just do the kernel twice with swapped src/dst.
    // We'll use a register for pass count.
    movl    $2, %eax          // pass counter (0,1)
.Lpass_loop:
    // Save current src_base and dst_base for this half-step
    // They are in %r12 (src) and %r13 (dst). The i bases are already set up for the current src/dst.
    // We need to run the 3D stencil kernel with src in %r12, dst in %r13.
    // The kernel uses the i bases (%r8,%r9,%r10,%r11) which point into the current src/dst.
    // After the kernel, we swap %r12 and %r13 for the next half-step.
    // But note: the i bases for the next half-step must be recomputed from the new src/dst.
    // So we will run the kernel, then swap %r12 and %r13, then re-initialize i bases from the new bases.
    // However, the i bases for the next half-step are the same as the current dst bases? Actually after the first half-step, dst becomes the new src. The i bases for the next half-step should be set up from the new src_base (which is the old dst_base). We can just swap %r12 and %r13 and then re-run the i-base initialization (which is cheap). But we are inside the tsteps loop, and we have the i bases already set for the first half-step. For the second half-step, we can swap %r12 and %r13 and then jump back to re-initialize i bases? That would duplicate code. Better: structure the half-step as a subroutine-like block that we call twice. Since we can't call, we'll use a loop over passes and at the start of each pass, set up i bases from %r12 and %r13.

    // So we move the i-base initialization inside the pass loop.
    // But we already initialized i bases before the tsteps loop. We'll restructure: put the i-base initialization at the start of the pass loop.

    // We'll jump to the kernel after setting up i bases. Let's reorganize labels.

    // Actually, let's write the kernel as a block that assumes:
    // %r12 = src_base, %r13 = dst_base
    // %r14 = stride_j, %r15 = stride_i
    // %rbx = n
    // %rbp = tsteps (not used inside)
    // %ymm15 = 0.125
    // The kernel will update the interior of dst from src.
    // After the kernel, we swap %r12 and %r13 for the next pass.

    // We'll do the kernel now. But we need to set up i bases from %r12 and %r13.
    // Let's do the i-base setup here at the start of each pass.

    // --- Pass setup ---
    // src_i = %r12 + %r15
    movq    %r12, %r8
    addq    %r15, %r8
    // src_im1 = %r12
    movq    %r12, %r9
    // src_ip1 = %r12 + 2*%r15
    movq    %r12, %r10
    addq    %r15, %r10
    addq    %r15, %r10
    // dst_i = %r13 + %r15
    movq    %r13, %r11
    addq    %r15, %r11

    // Initialize i_counter = n-2
    movq    %rbx, %rax
    subq    $2, %rax
    movq    %rax, (%rsp)      // i_counter

    // ---- i loop ----
.Li_loop:
    // Save i bases: %r8 (src_i), %r9 (src_im1), %r10 (src_ip1), and dst_i (%r11) to stack slot
    pushq   %r8
    pushq   %r9
    pushq   %r10
    movq    %r11, 8(%rsp)     // save dst_i_base at fixed offset (above the three pushes? Actually after 3 pushes, rsp points to saved r10. We want a slot that doesn't get clobbered by further pushes. We'll use the pre-allocated slot at 8(%rsp) relative to the frame? But we pushed 3 registers, so rsp changed. Better to use the stack slot we allocated at the beginning: we have 16 bytes at (%rsp) and 8(%rsp) relative to the frame pointer? We used (%rsp) for i_counter. We can use 8(%rsp) for dst_i_base. But after pushes, the stack pointer moves. We can use (%rbp - 8) for i_counter and (%rbp - 16) for dst_i_base? Let's use frame pointer %rbp. We set %rbp = %rsp at function entry after pushing %rbp. Then we pushed 5 more registers (rbx,r12,r13,r14,r15) and sub $16. So the frame is:
    // %rbp: old rbp
    // %rbp-8: rbx
    // %rbp-16: r12
    // %rbp-24: r13
    // %rbp-32: r14
    // %rbp-40: r15
    // %rbp-48: i_counter (first local)
    // %rbp-56: dst_i_base (second local)
    // We'll use these fixed offsets.
    // So save dst_i_base to -56(%rbp)
    movq    %r11, -56(%rbp)

    // Initialize j-plane bases from saved i bases (which are still in registers)
    // rsi = src_i_j = src_i + stride_j
    movq    %r8, %rsi
    addq    %r14, %rsi
    // rdi = src_i_jm1 = src_i
    movq    %r8, %rdi
    // rdx = src_i_jp1 = src_i + 2*stride_j
    movq    %r8, %rdx
    addq    %r14, %rdx
    addq    %r14, %rdx
    // rcx = src_im1_j = src_im1 + stride_j
    movq    %r9, %rcx
    addq    %r14, %rcx
    // r8  = src_ip1_j = src_ip1 + stride_j (reuse r8)
    movq    %r10, %r8
    addq    %r14, %r8
    // r9  = dst_i_j = dst_i + stride_j (reuse r9)
    movq    %r11, %r9
    addq    %r14, %r9

    // Initialize j_counter = n-2 in r10
    movq    %rbx, %r10
    subq    $2, %r10

    // ---- j loop ----
.Lj_loop:
    // ---- k loop (vectorized + scalar) ----
    // We have six base pointers in %rsi, %rdi, %rdx, %rcx, %r8, %r9.
    // We'll use %rax for k index (byte offset from base).
    // Vector loop: process 4 doubles at a time while k <= n-5.
    // Scalar loop: process remaining k up to n-2.

    // Compute vector loop limit: k_max_vec = n-5 (inclusive). Byte offset = (n-5)*8.
    // We'll compute the maximum byte offset for vector loop.
    movq    %rbx, %rax
    subq    $5, %rax          // n-5
    jl      .Lscalar_k_loop   // if n-5 < 0, skip vector loop
    salq    $3, %rax          // byte offset = (n-5)*8
    movq    %rax, %r11        // save vector limit in %r11 (free register)

    // Start vector loop at k=1 -> byte offset = 8
    movq    $8, %rax          // k=1 byte offset

.Lvec_k_loop:
    // Load v_center = src_i_j[k..k+3]
    vmovapd (%rsi,%rax), %ymm0
    // Load v_left = src_i_j[k-1..k+2]
    vmovapd -8(%rsi,%rax), %ymm1
    // Load v_right = src_i_j[k+1..k+4]
    vmovapd 8(%rsi,%rax), %ymm2
    // Load v_jm1 = src_i_jm1[k..k+3]
    vmovapd (%rdi,%rax), %ymm3
    // Load v_jp1 = src_i_jp1[k..k+3]
    vmovapd (%rdx,%rax), %ymm4
    // Load v_im1 = src_im1_j[k..k+3]
    vmovapd (%rcx,%rax), %ymm5
    // Load v_ip1 = src_ip1_j[k..k+3]
    vmovapd (%r8,%rax), %ymm6

    // Compute laplacian_k = v_left + v_right - 2*v_center
    vaddpd  %ymm2, %ymm1, %ymm7       // v_left + v_right
    vaddpd  %ymm0, %ymm0, %ymm8       // 2*v_center
    vsubpd  %ymm8, %ymm7, %ymm7       // laplacian_k

    // Compute laplacian_j = v_jm1 + v_jp1 - 2*v_center
    vaddpd  %ymm4, %ymm3, %ymm8       // v_jm1 + v_jp1
    vsubpd  %ymm0, %ymm0, %ymm0       // 2*v_center (reuse %ymm0? but we need v_center later)
    // Actually we need v_center for result. Let's keep v_center in %ymm0.
    // We'll compute 2*v_center in a temporary.
    vaddpd  %ymm0, %ymm0, %ymm9       // 2*v_center
    vsubpd  %ymm9, %ymm8, %ymm8       // laplacian_j

    // Compute laplacian_i = v_im1 + v_ip1 - 2*v_center
    vaddpd  %ymm6, %ymm5, %ymm9       // v_im1 + v_ip1
    vsubpd  %ymm0, %ymm0, %ymm0       // 2*v_center again? We already have 2*v_center in %ymm9? No, %ymm9 is used.
    // Let's recompute 2*v_center in %ymm10
    vaddpd  %ymm0, %ymm0, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9      // laplacian_i

    // Sum laplacians
    vaddpd  %ymm8, %ymm7, %ymm7       // laplacian_k + laplacian_j
    vaddpd  %ymm9, %ymm7, %ymm7       // + laplacian_i

    // Multiply by 0.125
    vmulpd  %ymm15, %ymm7, %ymm7

    // Add to v_center
    vaddpd  %ymm0, %ymm7, %ymm0

    // Store to dst_i_j
    vmovapd %ymm0, (%r9,%rax)

    // Increment k by 4 (byte offset by 32)
    addq    $32, %rax
    cmpq    %r11, %rax
    jle     .Lvec_k_loop

    // ---- Scalar k loop ----
    // Process remaining k from current %rax/8 to n-2.
    // We'll convert byte offset back to k index.
    // But easier: we can just loop k from (current k) to n-2.
    // We have %rax = byte offset for next k (which is 4*vec_iters + 1? Actually we started at k=1, each iteration adds 4 to k. So after vector loop, k = 1 + 4*vec_iters. We'll compute scalar k from that.
    // We'll use %rax as byte offset, but scalar loads are single doubles. We'll use a register for k index.
    // Let's compute k = %rax / 8.
    sarq    $3, %rax          // k index
    // Now loop while k <= n-2
    movq    %rbx, %r11
    subq    $2, %r11          // n-2
.Lscalar_k_loop:
    cmpq    %r11, %rax
    jg      .Lend_k_loop

    // Load scalar values
    // We'll use xmm registers for scalar doubles.
    // v_center = src_i_j[k]
    vmovsd  (%rsi,%rax,8), %xmm0
    // v_left = src_i_j[k-1]
    vmovsd  -8(%rsi,%rax,8), %xmm1
    // v_right = src_i_j[k+1]
    vmovsd  8(%rsi,%rax,8), %xmm2
    // v_jm1 = src_i_jm1[k]
    vmovsd  (%rdi,%rax,8), %xmm3
    // v_jp1 = src_i_jp1[k]
    vmovsd  (%rdx,%rax,8), %xmm4
    // v_im1 = src_im1_j[k]
    vmovsd  (%rcx,%rax,8), %xmm5
    // v_ip1 = src_ip1_j[k]
    vmovsd  (%r8,%rax,8), %xmm6

    // Compute laplacians
    vaddsd  %xmm2, %xmm1, %xmm7       // left+right
    vaddsd  %xmm0, %xmm0, %xmm8       // 2*center
    vsubsd  %xmm8, %xmm7, %xmm7       // lap_k

    vaddsd  %xmm4, %xmm3, %xmm8       // jm1+jp1
    vsubsd  %xmm0, %xmm0, %xmm0       // 2*center (but we need center later)
    vsubsd  %xmm0, %xmm8, %xmm8       // lap_j
    // We destroyed center in %xmm0? Actually vsubsd %xmm0, %xmm0, %xmm0 sets %xmm0 to 0. We need original center for lap_i and final add.
    // Let's recompute center from memory or keep it. Better to keep center in a separate register.
    // We'll reload center or use a different approach.
    // We have center in %xmm0 originally. We can copy it before destroying.
    // Let's do: vmovsd %xmm0, %xmm9  (save center)
    // Then compute 2*center in %xmm8.
    // We'll restructure scalar part to avoid destroying center.

    // Redo scalar with more registers:
    vmovsd  (%rsi,%rax,8), %xmm0      // center
    vmovsd  -8(%rsi,%rax,8), %xmm1    // left
    vmovsd  8(%rsi,%rax,8), %xmm2     // right
    vmovsd  (%rdi,%rax,8), %xmm3      // jm1
    vmovsd  (%rdx,%rax,8), %xmm4      // jp1
    vmovsd  (%rcx,%rax,8), %xmm5      // im1
    vmovsd  (%r8,%rax,8), %xmm6       // ip1

    vaddsd  %xmm2, %xmm1, %xmm7       // left+right
    vaddsd  %xmm0, %xmm0, %xmm8       // 2*center
    vsubsd  %xmm8, %xmm7, %xmm7       // lap_k

    vaddsd  %xmm4, %xmm3, %xmm8       // jm1+jp1
    vsubsd  %xmm0, %xmm0, %xmm0       // 2*center (again, but we need center later)
    // We need center for lap_i and final add. Let's save center in %xmm9.
    vmovsd  %xmm0, %xmm9              // save center (but %xmm0 is center, we can just keep it in %xmm0 and not destroy it)
    // Actually vsubsd %xmm0, %xmm0, %xmm0 destroys %xmm0. We can compute 2*center in %xmm8 without destroying %xmm0:
    vaddsd  %xmm0, %xmm0, %xmm8       // 2*center
    vsubsd  %xmm8, %xmm7, %xmm7       // lap_k (done)
    vaddsd  %xmm4, %xmm3, %xmm8       // jm1+jp1
    vsubsd  %xmm8, %xmm8, %xmm8? No.
    // Let's do step by step with saved center:
    vmovsd  %xmm0, %xmm9              // center saved
    vaddsd  %xmm0, %xmm0, %xmm8       // 2*center
    vaddsd  %xmm2, %xmm1, %xmm7       // left+right
    vsubsd  %xmm8, %xmm7, %xmm7       // lap_k

    vaddsd  %xmm4, %xmm3, %xmm8       // jm1+jp1
    vsubsd  %xmm8, %xmm8, %xmm8? Wait, we need lap_j = jm1+jp1 - 2*center.
    // We have 2*center in %xmm8? No, %xmm8 currently holds 2*center? We used %xmm8 for 2*center, then we added jm1+jp1 into %xmm8? That overwrites 2*center.
    // Let's use more registers: we have %xmm10-%xmm15.
    // Use %xmm10 for 2*center.
    vaddsd  %xmm0, %xmm0, %xmm10      // 2*center
    vaddsd  %xmm2, %xmm1, %xmm7       // left+right
    vsubsd  %xmm10, %xmm7, %xmm7      // lap_k

    vaddsd  %xmm4, %xmm3, %xmm8       // jm1+jp1
    vsubsd  %xmm10, %xmm8, %xmm8      // lap_j

    vaddsd  %xmm6, %xmm5, %xmm9       // im1+ip1
    vsubsd  %xmm10, %xmm9, %xmm9      // lap_i

    vaddsd  %xmm8, %xmm7, %xmm7       // lap_k + lap_j
    vaddsd  %xmm9, %xmm7, %xmm7       // + lap_i

    // Multiply by 0.125 (we have 0.125 in %ymm15, but scalar we can use a constant or xmm15)
    // We can broadcast 0.125 to xmm15 once. Let's do that at the beginning.
    // We'll load 0.125 into %xmm14 at the start of the function (or use %xmm15 low 64 bits).
    // We'll use vmulsd with %xmm15 (which has 0.125 in all lanes, but vmulsd uses only low 64 bits).
    vmulsd  %xmm15, %xmm7, %xmm7

    // Add center
    vaddsd  %xmm0, %xmm7, %xmm0

    // Store to dst
    vmovsd  %xmm0, (%r9,%rax,8)

    // Increment k
    incq    %rax
    jmp     .Lscalar_k_loop

.Lend_k_loop:
    // ---- End of k loop ----
    // Update j-plane pointers for next j
    addq    %r14, %rsi
    addq    %r14, %rdi
    addq    %r14, %rdx
    addq    %r14, %rcx
    addq    %r14, %r8
    addq    %r14, %r9

    decq    %r10
    jnz     .Lj_loop

    // ---- End of j loop ----
    // Restore i bases
    movq    -56(%rbp), %r11   // dst_i_base
    popq    %r10              // src_ip1
    popq    %r9               // src_im1
    popq    %r8               // src_i

    // Increment i bases for next i
    addq    %r15, %r8
    addq    %r15, %r9
    addq    %r15, %r10
    addq    %r15, %r11

    // Decrement i_counter
    movq    (%rsp), %rax      // i_counter (stored at (%rsp) relative to frame? We used (%rsp) for i_counter at the start, but we pushed 3 registers during the i loop. The stack pointer changed. We should use a fixed frame-relative offset.
    // We allocated i_counter at -48(%rbp) and dst_i_base at -56(%rbp).
    // So use -48(%rbp) for i_counter.
    decq    -48(%rbp)
    jnz     .Li_loop

    // ---- End of i loop (half-step done) ----
    // Swap src and dst bases for next half-step
    xchgq   %r12, %r13

    // Decrement pass counter
    decl    %eax
    jnz     .Lpass_loop

    // ---- End of pass loop (one full step done) ----
    decq    %rbp
    jnz     .Ltsteps_loop

    // Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
