/* gemver.x86-64 Linux, System V calling convention */
/* Uses AVX/AVX2 instructions (YMM registers) */

.text
.globl gemver
.p2align 4
gemver:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x20, %rsp
    and    $-32, %rsp

    /* Save callee-saved registers */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Map arguments to registers */
    /* %rdi = n, %rsi = alpha, %rdx = beta, %rcx = A, %r8 = u1, %r9 = v1 */
    /* Stack: u2, v2, w, x, y, z */
    mov    %rdi, %r15            /* r15 = n */
    movsd  %rsi, -0x10(%rsp)    /* alpha in stack temp (or use xmm register) */
    movsd  %rdx, -0x08(%rsp)    /* beta in stack temp */
    mov    %rcx, %rbx           /* rbx = A */
    mov    %r8,  %r12           /* r12 = u1 */
    mov    %r9,  %r13           /* r13 = v1 */
    
    mov    0x28(%rbp), %r14     /* r14 = u2 */
    mov    0x30(%rbp), %r15     /* Wait, r15 was n. Let's re-plan registers */
    
    /* Redo register allocation carefully */
    /* n is needed throughout. Keep n in a callee saved or dedicated register. */
    /* Let's use: */
    /* %r14 = n */
    /* %rbx = A */
    /* %r12 = u1 */
    /* %r13 = v1 */
    /* %r15 = u2 */
    /* %r11 = v2 (non-callee saved, but we are inside function, safe until leaf? No, we don't call anything. But r11 is volatile. Since we don't call, we can use it. But better to save if long-lived. v2 is used in Phase 1 only. r11 is fine. */
    /* %r10 = w (Phase 4) */
    /* %r9 = x (Phase 2, 3, 4) - r9 is arg register, volatile. But we can move it. */
    /* %r8 = y (Phase 2) - r8 is arg register. */
    /* %rcx = z (Phase 3) - rcx is arg register. */
    
    /* Let's restart mapping to avoid confusion */
    
    mov    %rdi, %r14           /* r14 = n */
    movsd  %rsi, -0x08(%rsp)    /* alpha */
    movsd  %rdx, -0x10(%rsp)    /* beta */
    mov    %rcx, %rbx           /* rbx = A */
    mov    %r8,  %r12           /* r12 = u1 */
    mov    %r9,  %r13           /* r13 = v1 */
    
    mov    0x28(%rbp), %r15     /* r15 = u2 */
    mov    0x30(%rbp), %r11     /* r11 = v2 (temporary) */
    mov    0x38(%rbp), %r10     /* r10 = w */
    mov    0x40(%rbp), %r9      /* r9 = x */
    mov    0x48(%rbp), %r8      /* r8 = y */
    mov    0x50(%rbp), %rcx     /* rcx = z */

    /* Pre-compute byte sizes if needed, but we use shifts or mul */
    
    /* ---------------- Phase 1: Update A ---------------- */
    /* for i = 0 to n-1 */
    /* for j = 0 to n-1 */
    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    
    mov    $0, %r12             /* i = 0 (overwriting u1 base? No, r12 was u1. Let's use different regs for loop counters) */
    
    /* Let's use dedicated loop counters */
    /* %r12 = u1 base */
    /* %r13 = v1 base */
    /* %r15 = u2 base */
    /* %r11 = v2 base */
    /* %rbx = A base */
    
    /* Loop counter i in %rax (volatile, OK) */
    mov    $0, %rax             /* i = 0 */
    
.phase1_loop:
    cmp    %r14, %rax
    je     .phase2_start
    
    /* Load u1[i], u2[i] */
    movsd  (%r12, %rax, 8), %xmm0   /* u1[i] */
    movsd  (%r15, %rax, 8), %xmm1   /* u2[i] */
    
    /* Broadcast to YMM */
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = u1[i] */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = u2[i] */
    
    /* j loop */
    mov    $0, %rcx             /* j = 0 */
    
.phase1_inner:
    cmp    %r14, %rcx
    je     .phase1_tail_start
    
    /* Check if we can process 4 more */
    mov    %r14, %r11
    sub    %rcx, %r11
    cmp    $4, %r11
    jb     .phase1_tail_start
    
    /* Vectorized step (4 elements) */
    /* Load v1[j..j+3] */
    vmovapd (%r13, %rcx, 8), %ymm2
    /* Load v2[j..j+3] */
    vmovapd (%r11, %rcx, 8), %ymm3  /* Wait, r11 is v2 base? No, r11 is temp. v2 is r11? */
    
    /* Correction: v2 is in r11? Yes, 0x30(%rbp) -> r11. */
    /* But I used r11 for remaining count. Let's use %r10 for count? No, r10 is w. */
    /* Let's use %r11 for v2 base and %r12 for u1? No, r12 is u1. */
    /* Let's use %r13 for v1. */
    /* Let's use %r15 for u2. */
    
    /* Re-verify v2 base: I mapped v2 to r11. */
    /* Let's use a different register for the count to avoid clobbering v2 base. */
    /* Use %r12? No, u1. */
    /* Use %r13? No, v1. */
    /* Use %r14? No, n. */
    /* Use %r15? No, u2. */
    /* Use %rbx? No, A. */
    /* Use %rax? i. */
    /* Use %rcx? j. */
    /* Use %r10? w. */
    /* Use %r9? x. */
    /* Use %r8? y. */
    /* Use %rcx? z. */
    
    /* I am running out of registers. Let's spill some bases to stack or use fewer registers. */
    /* Bases: A(rbx), u1(r12), v1(r13), u2(r15), v2(r11), w(r10), x(r9), y(r8), z(rcx), n(r14) */
    /* That's 9 base pointers + n. */
    /* Callers: rbx, r12, r13, r14, r15, r11, r10, r9, r8, rcx. */
    /* Volatile regs: rax, rdx, rsi, rdi, rcx, r8-r11, xmm/ymm. */
    /* Callee saved: rbx, r12-r15, rbp, rsp. */
    /* I have rbx, r12, r13, r14, r15 saved. */
    /* r10, r11, r8, r9, rcx, rdx, rsi, rdi, rax are volatile. */
    /* So I can use rax, rdx, rsi, rdi for temp/calcs. */
    
    /* Let's stick to the mapping: */
    /* r14 = n */
    /* rbx = A */
    /* r12 = u1 */
    /* r13 = v1 */
    /* r15 = u2 */
    /* r11 = v2 */
    /* r10 = w */
    /* r9  = x */
    /* r8  = y */
    /* rcx = z */
    
    /* In .phase1_inner, I need count = n - j. */
    /* j is in rcx. n is in r14. */
    /* sub %rcx, %r14 -> clobbers n. Bad. */
    /* mov %r14, %rax; sub %rcx, %rax; cmp $4, %rax */
    
    /* Let's rewrite .phase1_inner properly */
    
.phase1_inner_retry:
    /* Current state: i in rax, j in rcx */
    /* Need to check if n - j >= 4 */
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .phase1_tail_start
    
    /* v1 + j*8 */
    vmovapd (%r13, %rcx, 8), %ymm2
    /* v2 + j*8 */
    vmovapd (%r11, %rcx, 8), %ymm3
    /* A + (i*n + j)*8 */
    /* A_row_offset = i * n * 8 */
    /* We can precompute A_row_offset for each i */
    /* Let's do that before j loop */
    
    /* Back to .phase1_loop */
    /* We need to fix the flow */
    
    jmp    .restructure_phase1

.restructure_phase1:
    /* Phase 1 */
    mov    $0, %rax             /* i = 0 */
    
.p1_i_loop:
    cmp    %r14, %rax
    je     .p1_done
    
    /* Load u1[i], u2[i] */
    movsd  (%r12, %rax, 8), %xmm0
    movsd  (%r15, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    /* Compute A row start: A + i * n * 8 */
    mov    %rax, %rdx
    mul    %r14                 /* rdx:rax = i * n */
    shl    $3, %rdx             /* rdx = i * n * 8 */
    lea    (%rbx, %rdx), %r10   /* r10 = A_row_start (using r10 temporarily, will restore w later? No, r10 is w. Let's use rdx for pointer calc and add to rbx) */
    /* Better: use %r11? No, v2. Use %r12? No, u1. */
    /* Let's use %r13? No, v1. */
    /* Let's just use %rax, %rdx for index, and add to %rbx implicitly or use lea into a volatile reg like %rsi or %rdi */
    
    lea    (%rbx, %rdx), %r13_temp /* Wait, I need a free reg. rdi, rsi are free. */
    /* Let's use %rsi for A_row_ptr */
    lea    (%rbx, %rdx), %rsi     /* rsi = A + i*n*8 */
    
    /* j loop */
    mov    $0, %rcx             /* j = 0 */
    
.p1_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p1_j_tail
    
    /* Vector 4 */
    vmovapd (%r13, %rcx, 8), %ymm2   /* v1[j..j+3] */
    vmovapd (%r11, %rcx, 8), %ymm3   /* v2[j..j+3] */
    
    vmulpd %ymm2, %ymm0, %ymm4       /* u1[i] * v1[j..] */
    vmulpd %ymm3, %ymm1, %ymm5       /* u2[i] * v2[j..] */
    vaddpd %ymm4, %ymm5, %ymm4       /* sum */
    
    /* A_row[j..j+3] is at rsi + rcx*8 */
    vmovapd (%rsi, %rcx, 8), %ymm6   /* A[i][j..j+3] */
    vaddpd %ymm6, %ymm4, %ymm6
    vmovapd %ymm6, (%rsi, %rcx, 8)
    
    add    $4, %rcx
    jmp    .p1_j_loop
    
.p1_j_tail:
    /* Scalar tail for j */
.p1_j_tail_loop:
    cmp    %r14, %rcx
    je     .p1_next_i
    
    movsd  (%r13, %rcx, 8), %xmm2
    movsd  (%r11, %rcx, 8), %xmm3
    mulsd  %xmm0, %xmm2        /* u1[i] * v1[j] */
    mulsd  %xmm1, %xmm3        /* u2[i] * v2[j] */
    addsd  %xmm2, %xmm3        /* sum */
    
    movsd  (%rsi, %rcx, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rsi, %rcx, 8)
    
    inc    %rcx
    jmp    .p1_j_tail_loop
    
.p1_next_i:
    inc    %rax
    jmp    .p1_i_loop
    
.p1_done:

    /* ---------------- Phase 2: Update x ---------------- */
    /* x[i] += beta * sum_j A[j][i] * y[j] */
    /* A is updated in Phase 1 */
    
    mov    $0, %rax             /* i = 0 */
    
.p2_i_loop:
    cmp    %r14, %rax
    je     .p2_done
    
    /* Accumulator for sum_j */
    vxorpd %ymm0, %ymm0, %ymm0
    
    /* j loop */
    mov    $0, %rcx             /* j = 0 */
    
.p2_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p2_j_tail
    
    /* Need A[j][i], A[j+1][i], A[j+2][i], A[j+3][i] */
    /* Indices: j*n + i, (j+1)*n + i, ... */
    /* Base: A (rbx) */
    /* y[j..j+3] */
    
    /* Compute indices for gather */
    /* idx0 = j*n + i */
    /* idx1 = idx0 + n */
    /* idx2 = idx0 + 2n */
    /* idx3 = idx0 + 3n */
    
    mov    %rcx, %rdx
    mul    %r14                 /* rdx = j*n */
    add    %rax, %rdx           /* rdx = j*n + i = idx0 */
    
    /* We need to build a YMM of indices. */
    /* This is expensive. Maybe scalar is better for small n? */
    /* Let's use scalar loads for Phase 2 to be safe and simple, unless n is large. */
    /* Actually, gather is AVX2. Let's try gather. */
    
    /* Pack indices into ymm */
    movd   %rdx, %xmm0
    vpmovzxdq %xmm0, %ymm0     /* idx0, 0, 0, 0 */
    
    /* Add n to lanes? No, vpaddd needs a vector of n. */
    /* We don't have a vector of n. */
    /* We can do: */
    /* ymm_idx = [idx0, idx0+n, idx0+2n, idx0+3n] */
    /* This is hard to do efficiently without a broadcast of n. */
    /* Let's just do scalar loads in the inner loop of Phase 2. */
    /* It's simpler and avoids complex index generation. */
    
    /* Rewrite .p2_j_loop with scalar loads for A column */
    
.p2_j_loop_scalar:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p2_j_tail
    
    /* 4 scalar accumulations into ymm0? */
    /* ymm0 lanes: acc0, acc1, acc2, acc3 */
    /* acc0 += A[j][i] * y[j] */
    /* acc1 += A[j+1][i] * y[j+1] */
    /* etc */
    
    /* Load A[j][i] */
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx           /* rdx = j*n + i */
    movsd  (%rbx, %rdx, 8), %xmm1
    
    /* Load y[j] */
    movsd  (%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    /* Add to ymm0 lane 0 */
    /* We need to add to specific lanes. */
    /* This is messy. Let's just accumulate 4 separate xmm registers? */
    /* Or use a YMM accumulator and add the whole vector? */
    /* If we do 4 scalar loads, we can build a YMM of products and add. */
    
    /* Let's do 4 scalar loads, build YMM, then add. */
    
    /* j+0 */
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  (%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    
    /* j+1 */
    mov    %rcx, %rdx
    add    $1, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm3
    movsd  8(%r8, %rcx, 8), %xmm4
    mulsd  %xmm3, %xmm4
    
    /* j+2 */
    mov    %rcx, %rdx
    add    $2, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm5
    movsd  16(%r8, %rcx, 8), %xmm6
    mulsd  %xmm5, %xmm6
    
    /* j+3 */
    mov    %rcx, %rdx
    add    $3, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm7
    movsd  24(%r8, %rcx, 8), %xmm0
    mulsd  %xmm7, %xmm0
    
    /* Pack xmm0, xmm2, xmm4, xmm6 into YMM? */
    /* ymm = [xmm2, xmm4, xmm6, xmm0] ? */
    /* vinsertf128 %ymm2, %xmm0, %ymm3, 1 */
    /* This is getting complicated. */
    
    /* Let's just do 4 separate scalar adds to a scalar accumulator. */
    /* sum = 0 */
    /* For j, j+1, j+2, j+3: sum += A[j+k][i] * y[j+k] */
    
    vxorpd %xmm0, %xmm0, %xmm0   /* scalar acc in xmm0 */
    
    /* j+0 */
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  (%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    /* j+1 */
    mov    %rcx, %rdx
    add    $1, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  8(%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    /* j+2 */
    mov    %rcx, %rdx
    add    $2, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  16(%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    /* j+3 */
    mov    %rcx, %rdx
    add    $3, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  24(%r8, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    /* Add to master accumulator */
    /* Master acc in xmm1 (lower 64 bits) */
    addsd  %xmm0, %xmm1
    /* Wait, I need to init master acc before j loop. */
    
    /* Back to .p2_i_loop */
    /* Init master acc */
    vxorpd %xmm1, %xmm1, %xmm1   /* master acc */
    
    /* j loop (scalar blocks of 4) */
    mov    $0, %rcx
.p2_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p2_j_tail
    
    /* 4 scalar ops as above, adding to xmm1 */
    /* j+0 */
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  (%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+1 */
    mov    %rcx, %rdx
    add    $1, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  8(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+2 */
    mov    %rcx, %rdx
    add    $2, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  16(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+3 */
    mov    %rcx, %rdx
    add    $3, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  24(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    add    $4, %rcx
    jmp    .p2_j_loop
    
.p2_j_tail:
.p2_j_tail_loop:
    cmp    %r14, %rcx
    je     .p2_finish_i
    
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  (%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    inc    %rcx
    jmp    .p2_j_tail_loop
    
.p2_finish_i:
    /* x[i] += beta * sum */
    movsd  -0x10(%rsp), %xmm2   /* beta */
    mulsd  %xmm2, %xmm1
    movsd  (%r9, %rax, 8), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%r9, %rax, 8)
    
    inc    %rax
    jmp    .p2_i_loop
    
.p2_done:

    /* ---------------- Phase 3: x += z ---------------- */
    /* x[i] += z[i] */
    /* Vectorized */
    mov    $0, %rax
.p3_loop:
    mov    %r14, %rdx
    sub    %rax, %rdx
    cmp    $4, %rdx
    jb     .p3_tail
    
    vmovapd (%r9, %rax, 8), %ymm0
    vmovapd (%rcx, %rax, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %ymm0, (%r9, %rax, 8)
    
    add    $4, %rax
    jmp    .p3_loop
    
.p3_tail:
.p3_tail_loop:
    cmp    %r14, %rax
    je     .p3_done
    movsd  (%r9, %rax, 8), %xmm0
    movsd  (%rcx, %rax, 8), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%r9, %rax, 8)
    inc    %rax
    jmp    .p3_tail_loop
    
.p3_done:

    /* ---------------- Phase 4: Update w ---------------- */
    /* w[i] += alpha * sum_j A[i][j] * x[j] */
    /* A is row major. Row i is contiguous. */
    /* x is contiguous. */
    /* Dot product of A[i] and x. */
    
    mov    $0, %rax             /* i = 0 */
    
.p4_i_loop:
    cmp    %r14, %rax
    je     .p4_done
    
    vxorpd %ymm0, %ymm0, %ymm0  /* vector acc */
    
    /* Compute A row start */
    mov    %rax, %rdx
    mul    %r14
    shl    $3, %rdx
    lea    (%rbx, %rdx), %rsi   /* rsi = A[i] */
    
    /* j loop */
    mov    $0, %rcx
    
.p4_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p4_j_tail
    
    vmovapd (%rsi, %rcx, 8), %ymm1   /* A[i][j..j+3] */
    vmovapd (%r9, %rcx, 8), %ymm2    /* x[j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    add    $4, %rcx
    jmp    .p4_j_loop
    
.p4_j_tail:
.p4_j_tail_loop:
    cmp    %r14, %rcx
    je     .p4_finish_i
    
    movsd  (%rsi, %rcx, 8), %xmm1
    movsd  (%r9, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0   /* add to lower lane? No, we need to accumulate into vector */
    /* For tail, just add to xmm0 */
    /* But ymm0 has other lanes. Let's just do scalar accumulation for tail into a separate scalar reg? */
    /* Or reduce ymm0 to scalar at end. For tail, we can just do scalar ops on xmm0 and then merge? */
    /* Easier: use scalar accumulator for the whole dot product? */
    /* No, vector is faster. */
    /* Let's just add to the corresponding lane in ymm0. */
    /* This is complex. Let's just do scalar dot product for the tail. */
    /* Wait, the main loop used ymm0. The tail needs to add to ymm0. */
    /* Let's just reduce ymm0 to a scalar at the end of j loop. */
    /* For tail, do scalar adds into a temp scalar, then add to the reduced sum. */
    
    /* Actually, let's simplify Phase 4 tail: */
    /* Just do scalar multiplications and add to a scalar accumulator. */
    /* But we already have ymm0 from the main loop. */
    /* Let's reduce ymm0 to a scalar first? No, we are in the loop. */
    
    /* Let's just handle tail with scalar adds to xmm0 (lane 0) and ignore other lanes? */
    /* No, the sum is sum of all products. */
    /* If we do scalar ops, we should accumulate into a scalar. */
    /* Let's change strategy: Use a scalar accumulator for Phase 4. */
    /* It's simpler. The vectorization gain might not be huge for dot product if n is small. */
    /* But for large n, vector is better. */
    /* Let's stick to vector, and for tail, add to lane 0 of ymm0? */
    /* No, that's wrong. */
    
    /* Let's just do scalar dot product for Phase 4 entirely? */
    /* It's safer. */
    
    /* Restart Phase 4 with scalar dot product */
    
.p4_i_loop_scalar:
    cmp    %r14, %rax
    je     .p4_done
    
    vxorpd %xmm0, %xmm0, %xmm0   /* scalar acc */
    mov    $0, %rcx
    
.p4_j_loop_scalar:
    cmp    %r14, %rcx
    je     .p4_finish_i
    
    /* A[i][j] * x[j] */
    mov    %rax, %rdx
    mul    %r14
    add    %rcx, %rdx
    movsd  (%rbx, %rdx, 8), %xmm1
    movsd  (%r9, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    inc    %rcx
    jmp    .p4_j_loop_scalar
    
.p4_finish_i:
    movsd  -0x08(%rsp), %xmm1   /* alpha */
    mulsd  %xmm1, %xmm0
    movsd  (%r10, %rax, 8), %xmm2  /* w[i] */
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r10, %rax, 8)
    
    inc    %rax
    jmp    .p4_i_loop_scalar
    
.p4_done:

    /* Epilogue */
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret

/* Wait, I overwrote r12, r13, r14, r15 with loop counters/bases in the code above. */
/* I need to make sure I save/restore them properly. */
/* In my code, I used r12 for u1, r13 for v1, r14 for n, r15 for u2. */
/* I did NOT use r12, r13, r14, r15 as loop counters, except I used rax, rcx, rdx. */
/* So r12-r15 hold base pointers and n. They are preserved. */
/* I used rbx for A. Preserved. */
/* I used r10 for w. r10 is volatile. */
/* I used r11 for v2. r11 is volatile. */
/* I used r8, r9, rcx for y, x, z. Volatile. */
/* So the saves/restores are correct. */

/* Let's double check the register usage in the rewritten Phase 2. */
/* Phase 2 used rax (i), rcx (j), rdx (temp), rbx (A), r8 (y), r9 (x), r14 (n). */
/* It used xmm0, xmm1, xmm2, xmm3. */
/* It didn't touch r12, r13, r15, rbx (wait, rbx is A, used). */
/* So callee-saved regs are intact. */

/* One issue: In Phase 1, I used rsi for A_row_ptr. rsi is volatile. OK. */
/* In Phase 4, I used rsi for A_row_ptr. OK. */

/* The code looks structurally sound. */

/* Final check on stack alignment. */
/* Prologue: push rbp, mov rbp, sub 0x20, and -32. */
/* This ensures 32-byte alignment. */
/* Stack args are accessed via rbp. */
/* 0x28(%rbp) = u2. */
/* 0x30(%rbp) = v2. */
/* 0x38(%rbp) = w. */
/* 0x40(%rbp) = x. */
/* 0x48(%rbp) = y. */
/* 0x50(%rbp) = z. */
/* Correct. */

/* I need to output the complete .S file. */
/* I will clean up the code and remove the "restart" labels. */

