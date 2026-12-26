/*
 * 3D Heat Equation Solver - AVX2 Implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

.section .rodata
.align 32
.LC_six:        .quad 0x4018000000000000      # 6.0
.LC_eighth:     .quad 0x3fc0000000000000      # 0.125

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Precompute constants and strides ---------- */
    movq    %rsi, %r12            # r12 = n
    subq    $2, %r12              # r12 = n_minus_2 (interior loop bound)
    movq    %r12, %r13
    andq    $-4, %r13             # r13 = limit_vec_k = (n-2) & ~3

    /* stride_j = n * 8 (bytes) */
    movq    %rsi, %rbp
    imulq   $8, %rbp              # rbp = stride_j

    /* stride_i = n * stride_j = n*n*8 */
    movq    %rbp, %rbx
    imulq   %rsi, %rbx            # rbx = stride_i

    /* Broadcast constants to YMM registers */
    vbroadcastsd  .LC_six(%rip), %ymm14       # ymm14 = 6.0
    vbroadcastsd  .LC_eighth(%rip), %ymm15    # ymm15 = 0.125

    /* Save tsteps counter */
    movq    %rdi, %r14            # r14 = tsteps

    /* Array pointers: rsi = src, rdi = dst */
    movq    %rdx, %rsi            # rsi = A (initial source)
    movq    %rcx, %rdi            # rdi = B (initial dest)

    /* ============ Main tsteps loop ============ */
.tstep_loop:
    /* ----- Half-step 1: src=rsi, dst=rdi ----- */
    /* Inline half-step kernel */
    call    .half_step

    /* Swap source and destination pointers */
    xchgq   %rsi, %rdi

    /* ----- Half-step 2: src=rsi, dst=rdi ----- */
    call    .half_step

    /* Swap back so rsi=A, rdi=B for next tstep */
    xchgq   %rsi, %rdi

    /* Decrement tsteps counter and loop */
    decq    %r14
    jnz     .tstep_loop

    /* ---------- Epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret


/* ================================================================
 * Half-step kernel: updates dst from src for all interior points.
 * On entry:
 *   rsi = source array base
 *   rdi = destination array base
 *   rbx = stride_i (bytes)
 *   rbp = stride_j (bytes)
 *   r12 = n_minus_2
 *   r13 = limit_vec_k
 *   ymm14 = 6.0, ymm15 = 0.125
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rsi, rdi, ymm0-ymm13
 * Preserves: rbx, rbp, r12, r13, r14, r15
 * ================================================================ */
.align 16
.half_step:
    /* Save r14, r15 to use as base pointers for i-loop */
    pushq   %r14
    pushq   %r15

    /* Initialize base pointers for i=1:
     *   r14 = src_base_i       = src + stride_i
     *   r15 = src_base_i_north = src
     *   r11 = dst_base_i       = dst + stride_i
     */
    leaq    (%rsi,%rbx), %r14
    movq    %rsi, %r15
    leaq    (%rdi,%rbx), %r11

    /* i-loop counter in r8 */
    movq    $1, %r8             # i = 1

.i_loop:
    /* Initialize running pointers for j=1 from base pointers */
    leaq    (%r14,%rbp), %rdx           # center_ptr = src_base_i + stride_j
    leaq    (%r15,%rbp), %rcx           # north_ptr  = src_base_i_north + stride_j
    leaq    (%r14,%rbx), %rax           # tmp = src_base_i + stride_i
    addq    %rbp, %rax                  # south_ptr  = src_base_i + stride_i + stride_j
    movq    %r14, %rdi                  # west_ptr   = src_base_i
    leaq    (%r14,%rbp,2), %r9          # east_ptr   = src_base_i + 2*stride_j
    leaq    (%r11,%rbp), %r10           # dest_ptr   = dst_base_i + stride_j

    /* j-loop counter in r8 (reuse) */
    movq    $1, %r8             # j = 1

.j_loop:
    /* ----- Vectorized k-loop (4 doubles per iteration) ----- */
    /* k from 1 to limit_vec_k (r13), step 4. Use r10 as k counter? No, r10 is dest_ptr.
       Use rcx for k counter but rcx is north_ptr. Use r8 for k counter? r8 is j counter.
       Use a new register: we have r11 free (was dst_base_i, now we have r11 as dst_base_i but not used in inner loop).
       Actually we need k counter. Let's use r11 for k counter, but r11 is dst_base_i.
       Better: use r11 for k counter, save dst_base_i elsewhere? Or compute dest address from base.
       Let's restructure: keep dst_base_i in a saved register, use r11 for k counter.
       We have r14, r15, r11 saved. r11 currently holds dst_base_i. Let's move dst_base_i to stack or another reg.
       Actually we can compute dest_ptr = dst_base_i + j*stride_j + k*8. We have dest_ptr in r10.
       For k loop we can use an offset from dest_ptr. Let's use r10 as base and use indexed addressing with k.
       But we need to increment k. Use r8 for k counter? r8 is j counter.
       We have r8, r9, r10, r11 available. r9 is east_ptr. r10 is dest_ptr.
       Let's use r11 for k counter. Save dst_base_i in r8? No r8 is j counter.
       Use stack for dst_base_i? Or recompute.
       Simpler: use r8 for j counter, r9 for k counter. But r9 is east_ptr.
       We can reload east_ptr from base each j iteration.
       Let's do: in j loop, compute all pointers fresh from base pointers. Then use r8 for k counter.
    */

    /* Vector loop: k from 1 to limit_vec_k step 4 */
    movq    $1, %r8             # k = 1 (reuse r8 as k counter)

.k_vec_loop:
    /* Load center plane at k-1, k, k+1, k+2 (for left/center/right extraction) */
    vmovupd -8(%rdx,%r8,8), %ymm0       # center_low  = center[k-1 .. k+2]
    vmovupd  8(%rdx,%r8,8), %ymm1       # center_high = center[k+1 .. k+4]

    /* Shuffle to get center[k..k+3], left[k..k+3], right[k..k+3] */
    /* center:  ymm0[1], ymm0[2], ymm0[3], ymm1[0] */
    vpermpd   $0x93, %ymm0, %ymm2       # ymm2 = [ymm0[1], ymm0[0], ymm0[3], ymm0[2]] -> [k, k-1, k+2, k+1]
    vperm2f128 $0x21, %ymm0, %ymm1, %ymm3  # ymm3 = [ymm0[2], ymm0[3], ymm1[0], ymm1[1]] -> [k+1, k+2, k+1, k+2] wrong
    /* Better approach: use vpermpd with correct indices */
    /* We want:
       center = [k, k+1, k+2, k+3] = ymm0[1], ymm0[2], ymm0[3], ymm1[0]
       left   = [k-1, k, k+1, k+2] = ymm0[0], ymm0[1], ymm0[2], ymm0[3]
       right  = [k+1, k+2, k+3, k+4] = ymm0[2], ymm0[3], ymm1[0], ymm1[1]
    */
    /* left is just ymm0 */
    vmovapd %ymm0, %ymm4              # left = ymm0

    /* center: need ymm0[1], ymm0[2], ymm0[3], ymm1[0] */
    /* shuffle ymm0 to get [1,2,3,x] in low 128, then blend with ymm1[0] */
    vpermpd   $0x1B, %ymm0, %ymm5     # ymm5 = [ymm0[1], ymm0[2], ymm0[3], ymm0[0]] -> low128: k, k+1; high128: k+2, k-1
    vpermpd   $0x00, %ymm1, %ymm6     # ymm6 = [ymm1[0], ymm1[1], ymm1[2], ymm1[3]] -> low128: k+1, k+2
    vblendpd  $0x0C, %ymm6, %ymm5, %ymm5  # blend high128 of ymm6 into ymm5? mask 0x0C = 1100 -> take from ymm6 for elements 2,3
    /* Actually vblendpd blends 128-bit lanes. Let's use vperm2f128 and vpermpd. */
    /* Simpler: extract 128-bit lanes and shuffle */
    vextractf128 $0x01, %ymm0, %xmm7  # xmm7 = [k+2, k+3]? Wait ymm0 = [k-1, k, k+1, k+2]. High128 = [k+1, k+2]
    /* This is getting messy. Let's use a different load strategy:
       Load center[k..k+3] directly with vmovupd (%rdx,%r8,8)
       Load center[k-1..k+2] with vmovupd -8(%rdx,%r8,8)
       Load center[k+1..k+4] with vmovupd 8(%rdx,%r8,8)
       Then we have three vectors: center, left, right directly!
    */

    /* Restart vector loop with direct loads */
    vmovupd (%rdx,%r8,8), %ymm0       # center = center[k .. k+3]
    vmovupd -8(%rdx,%r8,8), %ymm1     # left   = center[k-1 .. k+2]
    vmovupd 8(%rdx,%r8,8), %ymm2      # right  = center[k+1 .. k+4]

    /* Load other planes */
    vmovupd (%rcx,%r8,8), %ymm3       # north
    vmovupd (%rax,%r8,8), %ymm4       # south
    vmovupd (%rdi,%r8,8), %ymm5       # west
    vmovupd (%r9,%r8,8), %ymm6        # east

    /* Compute laplacian = north + south + west + east + left + right - 6*center */
    vaddpd  %ymm4, %ymm3, %ymm7       # north + south
    vaddpd  %ymm6, %ymm5, %ymm5       # west + east
    vaddpd  %ymm5, %ymm7, %ymm7       # + west + east
    vaddpd  %ymm1, %ymm7, %ymm7       # + left
    vaddpd  %ymm2, %ymm7, %ymm7       # + right
    vmulpd  %ymm14, %ymm0, %ymm8      # 6 * center
    vsubpd  %ymm8, %ymm7, %ymm7       # laplacian

    /* Update: center + 0.125 * laplacian */
    vmulpd  %ymm15, %ymm7, %ymm7      # 0.125 * laplacian
    vaddpd  %ymm0, %ymm7, %ymm7       # result

    /* Store result */
    vmovupd %ymm7, (%r10,%r8,8)

    /* Next vector chunk */
    addq    $4, %r8
    cmpq    %r13, %r8
    jle     .k_vec_loop

    /* ----- Scalar cleanup loop ----- */
    leaq    1(%r13), %r8              # k = limit_vec_k + 1
    cmpq    %r12, %r8
    jg      .j_loop_done              # no scalar work

.k_scalar_loop:
    /* Load 7 doubles */
    movsd   (%rdx,%r8,8), %xmm0       # center
    movsd   (%rcx,%r8,8), %xmm1       # north
    movsd   (%rax,%r8,8), %xmm2       # south
    movsd   (%rdi,%r8,8), %xmm3       # west
    movsd   (%r9,%r8,8), %xmm4        # east
    movsd   -8(%rdx,%r8,8), %xmm5     # left
    movsd   8(%rdx,%r8,8), %xmm6      # right

    /* laplacian = north+south+west+east+left+right - 6*center */
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm0, %xmm7
    mulsd   .LC_six(%rip), %xmm7
    subsd   %xmm7, %xmm1
    mulsd   .LC_eighth(%rip), %xmm1
    addsd   %xmm0, %xmm1

    /* Store */
    movsd   %xmm1, (%r10,%r8,8)

    incq    %r8
    cmpq    %r12, %r8
    jle     .k_scalar_loop

.j_loop_done:
    /* Advance running pointers by stride_j for next j */
    addq    %rbp, %rdx
    addq    %rbp, %rcx
    addq    %rbp, %rax
    addq    %rbp, %rdi
    addq    %rbp, %r9
    addq    %rbp, %r10

    incq    %r8             # r8 was k counter, now use as j counter? No, we used r8 for k.
    /* We need a separate j counter. Let's use r11 for j counter. */
    /* But r11 is free (we used r10 for dest_ptr, r9 for east_ptr). */
    /* Actually we used r8 for k counter inside j loop. For j counter we need another reg.
       Let's restructure: use r8 for j counter, and use a different reg for k counter (e.g., r11).
       But r11 is dst_base_i. We can keep dst_base_i in memory or recompute.
       Let's save dst_base_i on stack and use r11 for k counter.
    */

    /* We'll fix register allocation in the complete rewrite below. */

    /* For now, placeholder */
    jmp     .j_loop_placeholder

/* We need to completely rewrite with correct register allocation. */

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12            # n
    subq    $2, %r12              # n_minus_2
    movq    %r12, %r13
    andq    $-4, %r13             # limit_vec_k

    movq    %rsi, %rbp
    imulq   $8, %rbp              # stride_j
    movq    %rbp, %rbx
    imulq   %rsi, %rbx            # stride_i

    vbroadcastsd .LC_six(%rip), %ymm14
    vbroadcastsd .LC_eighth(%rip), %ymm15

    movq    %rdi, %r14            # tsteps
    movq    %rdx, %rsi            # src = A
    movq    %rcx, %rdi            # dst = B

.tstep_loop:
    /* Half-step 1 */
    call    .do_half_step
    xchgq   %rsi, %rdi
    /* Half-step 2 */
    call    .do_half_step
    xchgq   %rsi, %rdi

    decq    %r14
    jnz     .tstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret


.align 16
.do_half_step:
    /* rsi = src, rdi = dst
       rbx = stride_i, rbp = stride_j
       r12 = n_minus_2, r13 = limit_vec_k
       ymm14 = 6.0, ymm15 = 0.125
       Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rsi, rdi, ymm0-ymm13
       Preserves: rbx, rbp, r12, r13, r14, r15
    */
    pushq   %r14
    pushq   %r15
    pushq   %rbx        /* save stride_i, we'll use rbx for something else? No, keep rbx as stride_i. Use stack for temp. */
    /* Actually we don't need to push rbx, it's callee-saved and we preserve it.
       But we need registers for base pointers. We have r14, r15 saved. Use them for src_base_i and src_base_i_north.
       Use r11 for dst_base_i.
    */

    /* r14 = src_base_i (i=1) = src + stride_i */
    leaq    (%rsi,%rbx), %r14
    /* r15 = src_base_i_north = src */
    movq    %rsi, %r15
    /* r11 = dst_base_i = dst + stride_i */
    leaq    (%rdi,%rbx), %r11

    /* i loop counter in r8 */
    movq    $1, %r8

.i_loop:
    /* j=1 pointers */
    leaq    (%r14,%rbp), %rdx       # center_ptr
    leaq    (%r15,%rbp), %rcx       # north_ptr
    leaq    (%r14,%rbx), %rax
    addq    %rbp, %rax              # south_ptr
    movq    %r14, %rdi              # west_ptr
    leaq    (%r14,%rbp,2), %r9      # east_ptr
    leaq    (%r11,%rbp), %r10       # dest_ptr

    /* j loop counter in r9? r9 is east_ptr. Use r10 for j counter? r10 is dest_ptr.
       Use r8 for i counter, r9 for j counter, r10 for k counter.
       But r9, r10 used for pointers. We can recompute pointers from base each iteration.
       Let's use r8 for i, r9 for j, r10 for k.
       Save base pointers in r11, r12? r12 is n_minus_2.
       We have r11 = dst_base_i, r14 = src_base_i, r15 = src_base_i_north.
       stride_i in rbx, stride_j in rbp.
    */

    /* j loop */
    movq    $1, %r9             # j = 1

.j_loop:
    /* Recompute pointers for this j from base pointers */
    /* center = src_base_i + j*stride_j */
    leaq    (%r14,%r9,8), %rdx      # wait, stride_j is in bytes, not elements.
    /* j is index, stride_j is bytes per row. So center = src_base_i + j * stride_j */
    imulq   %rbp, %r9, %rdx         # rdx = j * stride_j
    addq    %r14, %rdx              # center_ptr
    /* north */
    imulq   %rbp, %r9, %rcx
    addq    %r15, %rcx
    /* south = src_base_i + stride_i + j*stride_j */
    leaq    (%r14,%rbx), %rax
    addq    %rcx, %rax              # south_ptr (since rcx = j*stride_j + src_base_i_north? No)
    /* Better: south = src_base_i + stride_i + j*stride_j = (src_base_i + j*stride_j) + stride_i = center_ptr + stride_i */
    leaq    (%rdx,%rbx), %rax       # south_ptr = center_ptr + stride_i
    /* west = src_base_i + (j-1)*stride_j = center_ptr - stride_j */
    leaq    -8(%rdx,%rbp), %rdi     # west_ptr (since stride_j = n*8, but we need (j-1)*stride_j = j*stride_j - stride_j)
    /* Actually center_ptr = src_base_i + j*stride_j. west = src_base_i + (j-1)*stride_j = center_ptr - stride_j */
    subq    %rbp, %rdi              # west_ptr = center_ptr - stride_j
    /* east = src_base_i + (j+1)*stride_j = center_ptr + stride_j */
    leaq    (%rdx,%rbp), %r8        # east_ptr = center_ptr + stride_j (but r8 is i counter!)
    /* Conflict: r8 is i counter. Use r11 for east_ptr? r11 is dst_base_i. */
    /* We need to save i counter. Let's use r10 for i counter, r8 for east_ptr? No. */

    /* This is getting too register-starved. Let's use a different approach:
       Keep running pointers and update by stride_j each j iteration.
       Use r8 for i counter, r9 for j counter, r10 for k counter.
       Save base pointers in r11, r14, r15 (dst_base_i, src_base_i, src_base_i_north).
       Use rdx, rcx, rax, rdi, r11, r10 for running pointers.
    */

    /* Let's restart the half-step kernel with clean register allocation. */

    popq    %rbx
    popq    %r15
    popq    %r14
    ret

/* I need to write the complete correct version in one go. Let me plan registers carefully:

Callee-saved (preserved across heat3d): rbx, rbp, r12, r13, r14, r15
In half-step kernel (called from heat3d, so these are still callee-saved for kernel):
  rbx = stride_i
  rbp = stride_j
  r12 = n_minus_2
  r13 = limit_vec_k
  r14 = tsteps (but kernel doesn't need tsteps)
  r15 = free

Volatile: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

Kernel inputs: rsi=src, rdi=dst
Kernel outputs: dst updated

Register allocation in kernel:
  r14 = src_base_i (callee-saved, save/restore in kernel)
  r15 = src_base_i_north (callee-saved)
  r11 = dst_base_i (volatile, but we can use it since kernel doesn't call out)
  r8  = i counter
  r9  = j counter
  r10 = k counter
  rdx = center_ptr (running)
  rcx = north_ptr
  rax = south_ptr
  rdi = west_ptr
  rsi = dest_ptr (but rsi is src base! conflict)
  rsi is src base, we need it for base pointers. But we have src_base_i in r14.
  So we can use rsi for dest_ptr running.
  r8 = i counter
  r9 = j counter
  r10 = k counter

Wait: rsi is src base (input). We save src_base_i in r14. So we can overwrite rsi.
rdi is dst base. We save dst_base_i in r11. So we can overwrite rdi.

So:
  r14 = src_base_i
  r15 = src_base_i_north
  r11 = dst_base_i
  r8  = i loop counter
  r9  = j loop counter
  r10 = k loop counter
  rdx = center_ptr
  rcx = north_ptr
  rax = south_ptr
  rdi = west_ptr
  rsi = east_ptr? No, we need east_ptr and dest_ptr.
  We have r8, r9, r10 for counters. r11 for dst_base_i.
  Need two more pointers: east_ptr and dest_ptr.
  We can compute east_ptr = center_ptr + stride_j, dest_ptr = dst_base_i + j*stride_j.
  Or keep running pointers: update all by stride_j each j iteration.

Let's use running pointers:
  rdx = center_ptr
  rcx = north_ptr
  rax = south_ptr
  rdi = west_ptr
  r9  = east_ptr (but r9 is j counter)
  r10 = dest_ptr (but r10 is k counter)

We have only 6 pointer registers (rdx, rcx, rax, rdi, rsi, r8, r9, r10, r11) but r8,r9,r10,r11 used for counters/bases.
Actually we have 16 registers. Let's list:
  rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp, r8-r15.
Used: rbx=stride_i, rbp=stride_j, r12=n_minus_2, r13=limit_vec_k, r14=src_base_i, r15=src_base_i_north, r11=dst_base_i.
Free: rax, rcx, rdx, rsi, rdi, r8, r9, r10.
Need: i counter, j counter, k counter, center, north, south, west, east, dest = 9 pointers/counters.
But we can compute east = center + stride_j, dest = dst_base_i + j*stride_j (or running).
And we can reuse registers between loops.

Strategy:
  i loop (r8 counter):
    Initialize running pointers for j=1:
      rdx = center_ptr = r14 + rbp
      rcx = north_ptr = r15 + rbp
      rax = south_ptr = r14 + rbx + rbp
      rdi = west_ptr = r14
      r9  = east_ptr = r14 + 2*rbp
      r10 = dest_ptr = r11 + rbp
    j loop (r9 counter? but r9 is east_ptr). Use r10 for j counter? r10 is dest_ptr.
    Use r8 for i, r9 for j, r10 for k.
    But we need east_ptr and dest_ptr in registers.
    We can store east_ptr in r10, dest_ptr in r11? But r11 is dst_base_i.
    We can store dst_base_i on stack, free r11.
    Or compute dest_ptr from dst_base_i and j each time.
    Since we have imul, we can compute: dest_ptr = r11 + j*stride_j.
    Similarly east_ptr = r14 + (j+1)*stride_j.
    But we want to avoid imul in inner loop.
    Better: keep running pointers and update by stride_j.
    Use r9 for east_ptr, r10 for dest_ptr, and use a different register for j counter.
    We have r8 for i counter. Use r11 for j counter? r11 is dst_base_i.
    Save dst_base_i on stack (push/pop in kernel).
    Then r11 free for j counter.
    Registers:
      r8 = i counter
      r11 = j counter
      r9 = east_ptr
      r10 = dest_ptr
      rdx = center
      rcx = north
      rax = south
      rdi = west
      rsi = free (can use for k counter or temp)
    k counter: use r10? r10 is dest_ptr. Use rsi for k counter.
    But rsi is src base originally, but we have src_base_i in r14, so rsi free.
    So rsi = k counter.

Let's do it.

Kernel prologue:
  push r14, r15, r11 (save callee-saved we'll use, and dst_base_i)
  r14 = src_base_i = rsi + rbx
  r15 = src_base_i_north = rsi
  r11 = dst_base_i = rdi + rbx
  (rsi, rdi now free)

  i loop: r8 = 1 .. n_minus_2
    init pointers for j=1:
      rdx = r14 + rbp
      rcx = r15 + rbp
      rax = r14 + rbx + rbp
      rdi = r14
      r9  = r14 + 2*rbp
      r10 = r11 + rbp
    j loop: r11 = 1 .. n_minus_2
      k loop: rsi = 1 .. limit_vec_k step 4
        vector loads using rdx,rcx,rax,rdi,r9,r10 with index rsi*8
      k scalar: rsi = limit_vec_k+1 .. n_minus_2
      update pointers: add rbp to rdx,rcx,rax,rdi,r9,r10
      inc r11, loop
    update base pointers: add rbx to r14,r15,r11
    inc r8, loop
  pop r11, r15, r14
  ret

This looks good. Now implement vector part correctly with 3 loads for center/left/right.

Vector loads:
  vmovupd (rdx, rsi, 8), %ymm0     # center[k..k+3]
  vmovupd -8(rdx, rsi, 8), %ymm1   # left[k..k+3] = center[k-1..k+2]
  vmovupd 8(rdx, rsi, 8), %ymm2    # right[k..k+3] = center[k+1..k+4]
  vmovupd (rcx, rsi, 8), %ymm3     # north
  vmovupd (rax, rsi, 8), %ymm4     # south
  vmovupd (rdi, rsi, 8), %ymm5     # west
  vmovupd (r9, rsi, 8), %ymm6      # east

Then compute as before.

Let's write the complete assembly.
