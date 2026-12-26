.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Register allocation (System V AMD64 ABI):
     * rdi = tsteps
     * rsi = n
     * rdx = A (pointer)
     * rcx = B (pointer)
     * Callee-saved: rbx, rbp, r12-r15
     */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = tsteps */
    movq    %rsi, %r8           /* r8 = n */
    movq    %rdx, %r13          /* r13 = A base */
    movq    %rcx, %r14          /* r14 = B base */

    /* Compute n_minus_2 = n - 2 */
    leaq    -2(%r8), %rbp       /* rbp = n - 2 */

    /* Compute stride_i = n * n (elements), stride_j = n (elements) */
    imulq   %r8, %r8, %r9       /* r9 = n*n (stride_i) */
    movq    %rsi, %r15          /* r15 = n (stride_j) */

    /* Precompute stride_i_bytes = stride_i * 8, stride_j_bytes = stride_j * 8 */
    leaq    (%r9,%r9,4), %r10   /* r10 = stride_i * 5? No. */
    salq    $3, %r9             /* r9 = stride_i_bytes = n*n*8 */
    movq    %r15, %r11
    salq    $3, %r11            /* r11 = stride_j_bytes = n*8 */

    /* Constants in XMM registers */
    vmovsd  .LC_0125(%rip), %xmm7   /* 0.125 */
    vmovsd  .LC_6(%rip), %xmm6      /* 6.0 */

    /* Main time step loop */
.time_loop:
    /* --- Kernel 1: B = A + 0.125 * laplacian(A) --- */
    movq    %r13, %rdi          /* src = A */
    movq    %r14, %rsi          /* dst = B */
    call    .stencil_kernel

    /* --- Kernel 2: A = B + 0.125 * laplacian(B) --- */
    movq    %r14, %rdi          /* src = B */
    movq    %r13, %rsi          /* dst = A */
    call    .stencil_kernel

    decq    %r12
    jnz     .time_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* .stencil_kernel(src, dst)
 * Computes dst[i][j][k] = src[i][j][k] + 0.125 * laplacian(src)
 * for 1 <= i,j,k <= n-2
 * Arguments/Registers on entry:
 *   rdi = src base pointer
 *   rsi = dst base pointer
 *   r8  = n
 *   r9  = stride_i_bytes (n*n*8)
 *   r11 = stride_j_bytes (n*8)
 *   rbp = n_minus_2 (loop bound)
 *   xmm7 = 0.125
 *   xmm6 = 6.0
 * Clobbers: rax, rbx, rcx, rdx, rdi, rsi, xmm0-xmm5, flags
 */
.stencil_kernel:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = src base */
    movq    %rsi, %r13          /* r13 = dst base */
    movq    %r8, %r14           /* r14 = n (save) */
    movq    %r9, %r15           /* r15 = stride_i_bytes (save) */
    /* r11 = stride_j_bytes, rbp = n-2 already set */

    /* Loop i from 1 to n-2 */
    movq    $1, %rax            /* i = 1 */
.i_loop:
    cmpq    %rbp, %rax
    jg      .i_loop_end

    /* Compute plane base offset for this i: i * stride_i_bytes */
    imulq   %r15, %rax, %rbx    /* rbx = i * stride_i_bytes */
    leaq    (%r12,%rbx), %rdi   /* rdi = src plane base (i) */
    leaq    (%r13,%rbx), %rsi   /* rsi = dst plane base (i) */

    /* Loop j from 1 to n-2 */
    movq    $1, %rcx            /* j = 1 */
.j_loop:
    cmpq    %rbp, %rcx
    jg      .j_loop_end

    /* Compute row base offset for this j: j * stride_j_bytes */
    imulq   %r11, %rcx, %rdx    /* rdx = j * stride_j_bytes */
    leaq    (%rdi,%rdx), %rdi   /* rdi = src row base (i,j) */
    leaq    (%rsi,%rdx), %rsi   /* rsi = dst row base (i,j) */

    /* Loop k from 1 to n-2 */
    movq    $1, %rbx            /* k = 1 */
.k_loop:
    cmpq    %rbp, %rbx
    jg      .k_loop_end

    /* Element byte offset within row: k * 8 */
    leaq    (%rbx,%rbx,3), %rdx /* rdx = k * 4? No. */
    salq    $3, %rbx            /* rbx = k * 8 (byte offset for k) */
    /* Use rbx as k_offset. Restore k index in another register? */
    /* We only need k_offset for addressing. Loop counter can be separate. */
    /* But we need to increment k. Let's use rcx for k index, rdx for k_offset. */
    /* Actually, rbx is k_offset. We can increment by 8. */
    /* Let's restart k loop with rbx = 8 (k=1 offset). */

    /* The above imul/sal modified rcx/rbx. Need clean k loop. */
    jmp     .k_loop_restart

.k_loop_restart:
    /* rdi = src_row_base, rsi = dst_row_base */
    /* rbx = k byte offset, starts at 8 */
    movq    $8, %rbx
.k_loop2:
    cmpq    %rbp, %rbx
    ja      .k_loop2_end        /* Compare byte offset? rbp is n-2 (elements). */
    /* Convert rbp to byte bound: (n-2)*8. Or keep element counter. */
    /* Use rcx as k element counter. */
    movq    $1, %rcx
.k_loop3:
    cmpq    %rbp, %rcx
    jg      .k_loop3_end

    /* k byte offset = rcx * 8 */
    leaq    (%rcx,%rcx,3), %rdx
    salq    $1, %rdx            /* k*8 */

    /* Load center: src[i][j][k] */
    vmovsd  (%rdi,%rdx), %xmm0

    /* Load neighbors using rdi (src row base) and rdx (k offset) */
    /* k+1: offset + 8 */
    vmovsd  8(%rdi,%rdx), %xmm1
    /* k-1: offset - 8 */
    vmovsd  -8(%rdi,%rdx), %xmm2

    /* j+1 row: rdi + stride_j_bytes (r11) */
    vmovsd  (%rdi,%r11,%rdx), %xmm3     /* src[i][j+1][k] - wrong addressing mode */
    /* Addressing: base + index*scale + disp. r11 is stride_j_bytes. Scale must be 1. */
    /* (%rdi, %r11) is rdi + r11. (%rdi, %r11, 1) same. Can't add rdx too. */
    /* Need: rdi + r11 + rdx. Compute in register. */
    leaq    (%rdi,%r11), %rax         /* rax = src row j+1 base */
    vmovsd  (%rax,%rdx), %xmm3        /* j+1, k */

    /* j-1 row: rdi - stride_j_bytes */
    leaq    (%rdi,%r11,-1), %rax      /* rax = rdi - r11 */
    vmovsd  (%rax,%rdx), %xmm4        /* j-1, k */

    /* i+1 plane: rdi + stride_i_bytes (r15) */
    leaq    (%rdi,%r15), %rax         /* rax = src plane i+1, row j base */
    vmovsd  (%rax,%rdx), %xmm5        /* i+1, j, k */

    /* i-1 plane: rdi - stride_i_bytes */
    leaq    (%rdi,%r15,-1), %rax      /* rax = rdi - r15 */
    vmovsd  (%rax,%rdx), %xmm1        /* Reuse xmm1 for i-1 */

    /* Compute Laplacian:
     * sum_neighbors = (i+1) + (i-1) + (j+1) + (j-1) + (k+1) + (k-1)
     * laplacian = 0.125 * (sum_neighbors - 6*center)
     * result = center + laplacian
     */
    vaddsd  %xmm5, %xmm1, %xmm5       /* i+1 + i-1 (xmm5) */
    vaddsd  %xmm3, %xmm4, %xmm3       /* j+1 + j-1 (xmm3) */
    vaddsd  %xmm2, %xmm1, %xmm1       /* k+1 + k-1 (xmm1) - wait xmm2 is k-1, xmm1 was i-1? */
    /* Registers:
     * xmm0 = center
     * xmm1 = k+1 (loaded first)
     * xmm2 = k-1
     * xmm3 = j+1
     * xmm4 = j-1
     * xmm5 = i+1
     * xmm1 overwritten by i-1 load.
     */
    /* Reload k+1/k-1 or reorder. */
    /* Let's do: xmm1=k+1, xmm2=k-1, xmm3=j+1, xmm4=j-1, xmm5=i+1, xmm1 becomes i-1 (clobber). */
    /* Save k+1+k-1 first. */
    vaddsd  %xmm2, %xmm1, %xmm1       /* xmm1 = k+1 + k-1 */
    vaddsd  %xmm4, %xmm3, %xmm3       /* xmm3 = j+1 + j-1 */
    vaddsd  %xmm1, %xmm3, %xmm3       /* xmm3 = k_sum + j_sum */
    vaddsd  %xmm5, %xmm1, %xmm5       /* xmm5 = i+1 + i-1 (xmm1 is k_sum now, xmm5 is i+1) */
    /* i-1 is lost. Need to load i-1 into a reg not used for sum. */
    /* Use xmm2 for i-1. xmm2 was k-1, already summed into xmm1. */
    /* Load i-1 into xmm2. */
    leaq    (%rdi,%r15,-1), %rax
    vmovsd  (%rax,%rdx), %xmm2        /* xmm2 = i-1 */
    vaddsd  %xmm5, %xmm2, %xmm5       /* xmm5 = i+1 + i-1 */

    vaddsd  %xmm5, %xmm3, %xmm3       /* xmm3 = sum_neighbors */

    vmulsd  %xmm6, %xmm0, %xmm5       /* xmm5 = 6.0 * center */
    vsubsd  %xmm5, %xmm3, %xmm3       /* xmm3 = sum_neighbors - 6*center */
    vmulsd  %xmm7, %xmm3, %xmm3       /* xmm3 = 0.125 * (...) */
    vaddsd  %xmm0, %xmm3, %xmm3       /* xmm3 = center + ... */

    /* Store to dst */
    vmovsd  %xmm3, (%rsi,%rdx)

    incq    %rcx
    jmp     .k_loop3

.k_loop3_end:
    incq    %rcx              /* Wait, rcx is k counter. j counter is? */
    /* We used rcx for k. j counter was in? We used rcx for j earlier, then overwrote. */
    /* Registers: rax=i, rcx=j (outer), then rcx=k (inner). Need separate j counter. */
    /* Use rbx for j counter. */
    jmp     .j_loop_continue

/* Need to restructure loops with dedicated counters:
 * rax = i
 * rbx = j
 * rcx = k
 */
.i_loop:
    cmpq    %rbp, %rax
    jg      .i_loop_end

    imulq   %r15, %rax, %rdx    /* rdx = i * stride_i_bytes */
    leaq    (%r12,%rdx), %rdi   /* rdi = src plane i */
    leaq    (%r13,%rdx), %rsi   /* rsi = dst plane i */

    movq    $1, %rbx            /* j = 1 */
.j_loop:
    cmpq    %rbp, %rbx
    jg      .j_loop_end

    imulq   %r11, %rbx, %rdx    /* rdx = j * stride_j_bytes */
    leaq    (%rdi,%rdx), %rdi   /* rdi = src row i,j */
    leaq    (%rsi,%rdx), %rsi   /* rsi = dst row i,j */

    movq    $1, %rcx            /* k = 1 */
.k_loop:
    cmpq    %rbp, %rcx
    jg      .k_loop_end

    /* k byte offset */
    leaq    (%rcx,%rcx,3), %rdx
    salq    $1, %rdx            /* rdx = k*8 */

    /* Load center */
    vmovsd  (%rdi,%rdx), %xmm0

    /* k neighbors */
    vmovsd  8(%rdi,%rdx), %xmm1     /* k+1 */
    vmovsd  -8(%rdi,%rdx), %xmm2    /* k-1 */

    /* j neighbors */
    leaq    (%rdi,%r11), %rax       /* j+1 row base */
    vmovsd  (%rax,%rdx), %xmm3      /* j+1 */
    leaq    (%rdi,%r11,-1), %rax    /* j-1 row base */
    vmovsd  (%rax,%rdx), %xmm4      /* j-1 */

    /* i neighbors */
    leaq    (%rdi,%r15), %rax       /* i+1 plane, same row */
    vmovsd  (%rax,%rdx), %xmm5      /* i+1 */
    leaq    (%rdi,%r15,-1), %rax    /* i-1 plane, same row */
    vmovsd  (%rax,%rdx), %xmm1      /* i-1 (reuse xmm1) */

    /* Sum neighbors */
    vaddsd  %xmm2, %xmm1, %xmm1     /* xmm1 = (k+1) + (k-1) ... wait xmm1 is i-1 now. xmm2 is k-1. */
    /* xmm1 = i-1, xmm2 = k-1, xmm3 = j+1, xmm4 = j-1, xmm5 = i+1, xmm? = k+1 */
    /* k+1 is lost (was in xmm1). */
    /* Use xmm2 for k+1+k-1. xmm2 = k-1. xmm1 = k+1 (before overwrite). */
    /* Load k+1 into xmm1, k-1 into xmm2. */
    /* Load i+1 into xmm5, i-1 into xmm1? No. */
    /* Let's use:
     * xmm1 = k+1
     * xmm2 = k-1
     * xmm3 = j+1
     * xmm4 = j-1
     * xmm5 = i+1
     * xmm1 (free after k sum) -> i-1
     */
    vaddsd  %xmm2, %xmm1, %xmm2     /* xmm2 = k_sum */
    vaddsd  %xmm4, %xmm3, %xmm3     /* xmm3 = j_sum */
    vaddsd  %xmm2, %xmm3, %xmm3     /* xmm3 = k_sum + j_sum */
    /* xmm2 free */
    leaq    (%rdi,%r15,-1), %rax
    vmovsd  (%rax,%rdx), %xmm2      /* xmm2 = i-1 */
    vaddsd  %xmm5, %xmm2, %xmm5     /* xmm5 = i_sum */
    vaddsd  %xmm5, %xmm3, %xmm3     /* xmm3 = total neighbor sum */

    vmulsd  %xmm6, %xmm0, %xmm5     /* 6*center */
    vsubsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3

    vmovsd  %xmm3, (%rsi,%rdx)

    incq    %rcx
    jmp     .k_loop

.k_loop_end:
    /* Restore rdi, rsi to plane bases for next j */
    /* rdi was src row base. Plane base = rdi - j*stride_j_bytes */
    /* We have j in rbx, stride_j_bytes in r11. */
    /* But rdi, rsi were modified by leaq in j_loop setup. */
    /* Better: keep plane bases in r14, r15? r14=n, r15=stride_i_bytes. */
    /* Use r8, r9 for plane bases? r8=n, r9=stride_i_bytes. */
    /* Save plane bases before j loop. */
    jmp     .j_loop_inc

/* Complete rewrite with saved plane bases */
.stencil_kernel:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      /* src base */
    movq    %rsi, %r13      /* dst base */
    /* r8=n, r9=stride_i_bytes, r11=stride_j_bytes, rbp=n-2, xmm7=0.125, xmm6=6.0 */

    movq    $1, %rax        /* i */
.i_loop:
    cmpq    %rbp, %rax
    jg      .i_loop_end

    /* Plane base offsets */
    imulq   %r9, %rax, %rbx     /* rbx = i * stride_i_bytes */
    leaq    (%r12,%rbx), %r14   /* r14 = src plane i base */
    leaq    (%r13,%rbx), %r15   /* r15 = dst plane i base */

    movq    $1, %rbx            /* j */
.j_loop:
    cmpq    %rbp, %rbx
    jg      .j_loop_end

    /* Row base offsets */
    imulq   %r11, %rbx, %rcx    /* rcx = j * stride_j_bytes */
    leaq    (%r14,%rcx), %rdi   /* rdi = src row i,j */
    leaq    (%r15,%rcx), %rsi   /* rsi = dst row i,j */

    movq    $1, %rcx            /* k */
.k_loop:
    cmpq    %rbp, %rcx
    jg      .k_loop_end

    /* k byte offset */
    leaq    (%rcx,%rcx,3), %rdx
    salq    $1, %rdx            /* rdx = k*8 */

    /* Load center */
    vmovsd  (%rdi,%rdx), %xmm0

    /* k+1, k-1 */
    vmovsd  8(%rdi,%rdx), %xmm1
    vmovsd  -8(%rdi,%rdx), %xmm2

    /* j+1, j-1 */
    leaq    (%rdi,%r11), %rax
    vmovsd  (%rax,%rdx), %xmm3
    leaq    (%rdi,%r11,-1), %rax
    vmovsd  (%rax,%rdx), %xmm4

    /* i+1, i-1 */
    leaq    (%rdi,%r9), %rax
    vmovsd  (%rax,%rdx), %xmm5
    leaq    (%rdi,%r9,-1), %rax
    vmovsd  (%rax,%rdx), %xmm1  /* reuse xmm1 (was k+1) for i-1 */

    /* Sum: k_sum = xmm1(old)+xmm2 -> but xmm1 overwritten. */
    /* Order: sum k first into xmm2. */
    vaddsd  %xmm1, %xmm2, %xmm2     /* xmm2 = k+1 + k-1 (xmm1=k+1, xmm2=k-1) */
    /* Now xmm1 free. Load i-1 into xmm1. Done above. */
    vaddsd  %xmm4, %xmm3, %xmm3     /* xmm3 = j+1 + j-1 */
    vaddsd  %xmm2, %xmm3, %xmm3     /* xmm3 = k_sum + j_sum */
    vaddsd  %xmm1, %xmm5, %xmm5     /* xmm5 = i-1 + i+1 (xmm1=i-1, xmm5=i+1) */
    vaddsd  %xmm5, %xmm3, %xmm3     /* xmm3 = total sum */

    vmulsd  %xmm6, %xmm0, %xmm5     /* 6*center */
    vsubsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3

    vmovsd  %xmm3, (%rsi,%rdx)

    incq    %rcx
    jmp     .k_loop

.k_loop_end:
    incq    %rbx
    jmp     .j_loop

.j_loop_end:
    incq    %rax
    jmp     .i_loop

.i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 16
.LC_0125: .double 0.125
.LC_6:    .double 6.0

.size heat3d, .-heat3d

