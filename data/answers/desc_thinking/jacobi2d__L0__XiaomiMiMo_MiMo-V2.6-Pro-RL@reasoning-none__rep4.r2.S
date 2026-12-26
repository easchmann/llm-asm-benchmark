    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B);
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Locals at %rsp:
    //   0: tsteps
    //   8: n
    //  16: A
    //  24: B
    //  32: 0.2 constant (8 bytes)
    subq    $40, %rsp

    movq    %rdi, (%rsp)        // tsteps
    movq    %rsi, 8(%rsp)       // n
    movq    %rdx, 16(%rsp)      // A
    movq    %rcx, 24(%rsp)      // B

    // Store 0.2
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, 32(%rsp)
    vbroadcastsd 32(%rsp), %ymm15   // ymm15 = [0.2 x 4]
    vbroadcastsd 32(%rsp), %xmm14   // xmm14 = [0.2 x 2] for tail

    // Outer time loop
.Ltime_loop:
    cmpq    $0, (%rsp)
    jle     .Ldone

    // pass 1: A -> B
    movq    24(%rsp), %r15      // dst = B
    movq    16(%rsp), %r14      // src = A
    call    .Lpass

    // pass 2: B -> A
    movq    16(%rsp), %r15      // dst = A
    movq    24(%rsp), %r14      // src = B
    call    .Lpass

    decq    (%rsp)
    jmp     .Ltime_loop

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    // clear upper ymm state so we don't leave the CPU in a wider state
    vzeroupper
    ret

// ---------------------------------------------------------------------------
// .Lpass: performs one stencil sweep
//   r14 = src, r15 = dst, uses n at (%rsp)
//   clobbers rax, rbx, rcx, rdx, rsi, rdi, r8-r13, xmm0-xmm15, ymm
//   must preserve r12-r15, rbx (callee-saved used by caller)
// ---------------------------------------------------------------------------
// Note: we use .Lpass as an internal routine called with 'call'.
// Since it's inside the function, we must save/restore callee-saved regs
// that the outer logic uses: r14, r15 preserved; we only use caller-saved +
// rbx/r12/r13 (already saved at function entry, but we must leave them intact
// for the caller of jacobi2d). So .Lpass must preserve rbx, r12, r13.
// We'll just save them at the beginning of .Lpass.

.Lpass:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    24(%rsp), %r8       // n  (8(rsp from push trio)+8 = 24 offset from new rsp? Let's recompute)
    // rsp moved by 3 pushes (24 bytes). Original local area was at old rsp.
    // n is at old_rsp + 8 = new_rsp + 24 + 8 = new_rsp + 32
    movq    32(%rsp), %r8       // n

    // Row stride in bytes = n * 8
    leaq    (,%r8,8), %r9       // r9 = rowstride = 8n
    imulq   %r8, %r8            // r8 = n*n
    leaq    (,%r8,8), %r10      // r10 = total bytes = 8*n*n

    // usable n-2 width in elements
    // For loop bounds: i in [1, n-1), j in [1, n-1)

    movq    32(%rsp), %r11      // n
    subq    $1, %r11            // r11 = n-1

    // i starts at 1
    movq    $1, %rbx            // i
    // row base pointers
    // src_cur = src + i*rowstride
    // src_up  = src_cur - rowstride
    // src_dn  = src_cur + rowstride
    // dst_cur = dst + i*rowstride

    // initialize with i=1
    movq    %r14, %rsi
    addq    %r9, %rsi           // src_cur = src + 1*rowstride
    movq    %rsi, %rdx
    subq    %r9, %rdx           // src_up (i-1)
    movq    %rsi, %rdi
    addq    %r9, %rdi           // src_dn (i+1)
    movq    %r15, %rax
    addq    %r9, %rax           // dst_cur

.Li_loop:
    cmpq    %r11, %rbx
    jge     .Lpass_done

    // j loop. usable width in elements = (n-1) - 1 = n-2
    // We'll process vector of 4 doubles starting at j=1 until j <= n-5
    movq    32(%rsp), %rcx      // n
    subq    $5, %rcx            // j_max_vector = n-5  (last j where j+3 <= n-2)
    // if n < 6, rcx < 1 -> skip vector loop
    movq    $1, %r12            // j

    // vectorized loop (4 doubles per iteration)
.Lj_vec:
    cmpq    %rcx, %r12
    jg      .Lj_vec_done

    // offset = j * 8
    movq    %r12, %r13
    shlq    $3, %r13

    vmovupd (%rsi, %r13), %ymm0        // cur[j..j+3]
    vmovupd -8(%rsi, %r13), %xmm1      // cur[j-1..j+1] -> load 2 elems: j-1, j
    vextracti128 $1, %ymm0, %xmm2      // get upper half
    // Simpler: use unaligned loads and shuffle; or just do loads of 4 and use vbroadcast.
    // Let's do cleaner approach: load cur[j], cur[j-1], cur[j+1], up[j], down[j] each as ymm

    vmovupd (%rsi, %r13), %ymm0         // cur[j..j+3]
    // cur[j-1] ymm: load 4 doubles starting at cur[j-1]
    vmovupd -8(%rsi, %r13), %ymm3       // cur[j-1 .. j+2]
    vmovupd 8(%rsi, %r13), %ymm4        // cur[j+1 .. j+4]
    vmovupd (%rdx, %r13), %ymm5         // up[j..j+3]
    vmovupd (%rdi, %r13), %ymm6         // down[j..j+3]

    // sum them
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %r13)

    addq    $4, %r12
    jmp     .Lj_vec

.Lj_vec_done:
    // Tail: process remaining j values from r12 to n-2 (exclusive on upper bound j < n-1)
    movq    32(%rsp), %rcx
    subq    $1, %rcx               // rcx = n-1
.Lj_tail:
    cmpq    %rcx, %r12
    jge     .Lj_tail_done

    movq    %r12, %r13
    shlq    $3, %r13

    movsd   (%rsi, %r13), %xmm0
    addsd   -8(%rsi, %r13), %xmm0
    addsd   8(%rsi, %r13), %xmm0
    addsd   (%rdx, %r13), %xmm0
    addsd   (%rdi, %r13), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%rax, %r13)

    incq    %r12
    jmp     .Lj_tail

.Lj_tail_done:
    // advance to next row
    addq    %r9, %rsi        // src_cur += rowstride
    leaq    (%rsi, %r9), %rdi  // src_dn = src_cur + rowstride  (better: incremental)
    // Actually let's maintain properly:
    // src_dn was (i+1)*rowstride from src. New i => src_dn becomes (i+2)*rowstride
    // dst becomes (i+1)*rowstride
    // Simpler: bump pointers
    // src_up = old src_cur
    // src_cur = old src_dn
    // src_dn  = old src_dn + rowstride
    // dst_cur = old dst_cur + rowstride

    // Currently rsi = new src_cur (i+1)
    // Let rdx = old src_cur... but we lost it. Let's use another approach.

    // Let's recalc: before update, we had rsi=src_cur(i), rdx=src_up(i-1), rdi=src_dn(i+1)
    // After row is processed:
    //   new_src_up(i)   = rsi         (old src_cur)
    //   new_src_cur(i+1)= rdi         (old src_dn)
    //   new_src_dn(i+2) = rdi + rowstride
    //   new_dst_cur     = rax + rowstride

    // Oops - we already added r9 to rsi above. Let's redo this cleanly.

    // roll back
    subq    %r9, %rsi

    // Now: shift pointers
    // rdx (src_up) := rsi (old src_cur)
    movq    %rsi, %rdx
    // rsi (src_cur) := rdi (old src_dn)
    movq    %rdi, %rsi
    // rdi (src_dn) := old rdi + rowstride
    addq    %r9, %rdi
    // rax (dst_cur) += rowstride
    addq    %r9, %rax

    incq    %rbx
    jmp     .Li_loop

.Lpass_done:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
