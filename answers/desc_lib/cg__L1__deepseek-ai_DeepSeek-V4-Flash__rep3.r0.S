    .text
    .globl cg
    .type cg, @function

// Function signature:
// double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
// Arguments:
//   rdi = nx
//   rsi = ny
//   rdx = nz
//   rcx = iters
//   r8  = b
//   r9  = x
//   stack: work (at 8(%rsp) after return address)

// In the code below, we use:
//   total points = nx*ny*nz
//   We'll index loops with pointers.

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Save arguments that might be overwritten
    mov     %rdi, %r10        // nx
    mov     %rsi, %r11        // ny
    mov     %rdx, %r12        // nz
    mov     %rcx, %r13        // iters
    mov     %r8, %r14         // b
    mov     %r9, %r15         // x

    // work pointer from stack
    mov     16(%rbp), %rbx    // work (since we pushed 5 regs + rbp => at 8+8*5 = 48, but after push rbp = 16)
    // Actually: after push rbp, rsp=rbp-8; push rbx r12 r13 r14 r15 => rbp-48. So work is at rbp+16.
    // (Adjust accordingly)

    // Compute total = nx*ny*nz
    mov     %r10, %rax
    imul    %r11, %rax
    imul    %r12, %rax
    mov     %rax, %r9         // total count (long)

    // Allocate work arrays in caller-provided work buffer.
    // We need: 
    //   p   = work
    //   q   = work + total
    //   r   = work + 2*total
    // We'll compute r as w2.

    // zero out arrays not needed; we will compute as needed.

    // Step 1: r = b - A(x), p = r, rr = r.r
    // We'll compute A(x) into q area first, then r = b - q, then p = r, rr = sum r*r.

    // Compute q = A(x)
    // We'll just use q pointer = work + total.
    mov     %rbx, %rdi        // work -> p
    mov     %rbx, %rsi
    add     %r9, %rsi         // work + total -> q
    mov     %rbx, %rdx
    add     %r9, %rdx
    add     %r9, %rdx         // work + 2*total -> r

    // Save pointers for later
    mov     %rdi, %r8         // p
    mov     %rsi, %r9         // q
    mov     %rdx, %r10        // r

    // Compute A(x)
    // We'll compute for each point (i,j,k):
    //   val = 6*x[idx] - (left if i>0) - (right if i<nx-1) - ... 
    //   store into q[idx]

    // First zero the q array (to accumulate boundary conditions)
    mov     %r9, %rdi
    mov     %r9, %r11         // save q
    xor     %eax, %eax
    mov     %r9, %rcx
    mov     %r9, %rdx
    // Simpler: loop over all points and compute directly.

    // We'll compute A(x) point by point. 
    // For each point, sum the 6 contributions with boundary checks.

    // Approach: zero out q array, then accumulate contributions.
    mov     %r9, %rdi
    mov     %r9, %rsi
    mov     %r9, %rdx
    // We'll just do a triple loop with pointer arithmetic.

    // Use registers:
    //   rbx = total count
    //   r12 = nz
    //   r13 = ny
    //   r14 = nx
    //   r15 = x
    //   r8 = p (work)
    //   r9 = q (work+total)
    //   r10 = r (work+2*total)

    // First zero q and r
    xor     %eax, %eax
    mov     %r9, %rdi
    mov     %r9, %rcx
    mov     %r9, %rdx
    // use SSE to zero q and r arrays
    mov     %r9, %rdi
    mov     %r9, %rsi
    mov     %r9, %rdx
    // Actually just do loop
    mov     %r9, %rdi
    mov     %r9, %rsi
    mov     %r9, %rdx

    // Zero q
    mov     %r9, %rdi
    mov     %r9, %rsi
    mov     %r9, %rdx
    pxor    %xmm0, %xmm0
    mov     %r9, %r11
    mov     %rbx, %rcx
    // We'll just do a simple loop:
.Lzero_q:
    test    %rcx, %rcx
    jle     .Lzero_done
    movupd  %xmm0, (%r11)
    add     $16, %r11
    sub     $2, %rcx
    jmp     .Lzero_q
.Lzero_done:
    // handle odd if any
    // For simplicity, since sizes are arbitrary, we'll use scalar loop for now.

    // Better: just do scalar loops for everything to keep it simple.

    // We'll write a simpler implementation: compute A(x) directly into q.

    // We'll use three nested loops: for i in 0..nx-1, for j in 0..ny-1, for k in 0..nz-1
    // index = (i*ny + j)*nz + k

    // Set up loop counters:
    movq    $0, %rax          // i
.Lloop_i:
    movq    $0, %rbx          // j
.Lloop_j:
    movq    $0, %rcx          // k
.Lloop_k:
    // compute index = ((i*ny + j)*nz + k)
    mov     %rax, %rdx
    imul    %r13, %rdx        // i*ny
    add     %rbx, %rdx        // +j
    imul    %r12, %rdx        // *nz
    add     %rcx, %rdx        // +k

    // load x[idx]
    lea     (%r15,%rdx,8), %rsi
    movsd   (%rsi), %xmm0     // 6*x

    // A = 6*x
    movsd   %xmm0, %xmm1
    addpd   %xmm0, %xmm0
    addpd   %xmm0, %xmm0
    // Actually we want 6*x => x*4 + x*2
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2      // 2*x
    addsd   %xmm0, %xmm2      // 3*x
    addsd   %xmm0, %xmm2      // 4*x
    addsd   %xmm0, %xmm2      // 5*x
    addsd   %xmm0, %xmm2      // 6*x
    movsd   %xmm2, %xmm3      // accumulate in xmm3

    // subtract left neighbor if i>0
    test    %rax, %rax
    jle     .Lskip_left
    // index - nz*ny
    mov     %r12, %rsi
    imul    %r13, %rsi        // ny*nz
    mov     %rdx, %rdi
    sub     %rsi, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_left:

    // subtract right neighbor if i<nx-1
    mov     %r14, %rsi
    sub     $1, %rsi
    cmp     %rax, %rsi
    jle     .Lskip_right
    // index + nz*ny
    mov     %r12, %rsi
    imul    %r13, %rsi
    mov     %rdx, %rdi
    add     %rsi, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_right:

    // subtract down neighbor if j>0
    test    %rbx, %rbx
    jle     .Lskip_down
    // index - nz
    mov     %rdx, %rdi
    sub     %r12, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_down:

    // subtract up neighbor if j<ny-1
    mov     %r13, %rsi
    sub     $1, %rsi
    cmp     %rbx, %rsi
    jle     .Lskip_up
    // index + nz
    mov     %rdx, %rdi
    add     %r12, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_up:

    // subtract back neighbor (k>0)
    test    %rcx, %rcx
    jle     .Lskip_back
    // index - 1
    mov     %rdx, %rdi
    sub     $1, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_back:

    // subtract front neighbor (k<nz-1)
    mov     %r12, %rsi
    sub     $1, %rsi
    cmp     %rcx, %rsi
    jle     .Lskip_front
    // index + 1
    mov     %rdx, %rdi
    add     $1, %rdi
    movsd   (%r15,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_front:

    // store to q[idx]
    lea     (%r9,%rdx,8), %rsi
    movsd   %xmm3, (%rsi)

    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lloop_k
    inc     %rbx
    cmp     %r13, %rbx
    jl      .Lloop_j
    inc     %rax
    cmp     %r14, %rax
    jl      .Lloop_i

    // Now compute r = b - q
    // Also compute rr = r.r
    xor     %eax, %eax        // index counter
    pxor    %xmm7, %xmm7      // rr accumulator
.Lloop_r:
    movsd   (%r14,%rax,8), %xmm0  // b[idx]
    movsd   (%r9,%rax,8), %xmm1   // q[idx]
    subsd   %xmm1, %xmm0          // r = b - q
    movsd   %xmm0, (%r10,%rax,8)  // store r
    // rr += r*r
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    inc     %rax
    cmp     %rbx_total, %rax
    jl      .Lloop_r

    // p = r
    // copy r to p
    xor     %eax, %eax
.Lloop_pcopy:
    movsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rbx_total, %rax
    jl      .Lloop_pcopy

    // rr is in xmm7

    // Save total count for later (in rbx we already have)
    mov     %rbx_total, %r11

    // Main iteration loop
    mov     %r13, %rcx        // iters counter
    test    %rcx, %rcx
    jle     .Lend

.Liter_loop:
    // compute q = A(p)
    // We'll compute like before but with p as input, output to q
    // We'll use p array (r8) and write to q (r9)
    // We need p array same size.

    // zero out q (we'll overwrite anyway, but need to accumulate for bounds)
    // Instead, compute A(p) directly like before, with p as input.

    // Similar triple loop, with input p (r8), output q (r9)
    movq    $0, %rax          // i
.Lloop_i2:
    movq    $0, %rbx          // j
.Lloop_j2:
    movq    $0, %rcx          // k
.Lloop_k2:
    // index
    mov     %rax, %rdx
    imul    %r13, %rdx
    add     %rbx, %rdx
    imul    %r12, %rdx
    add     %rcx, %rdx

    // 6 * p[idx]
    lea     (%r8,%rdx,8), %rsi
    movsd   (%rsi), %xmm0
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2   // 6p
    movsd   %xmm2, %xmm3

    // left
    test    %rax, %rax
    jle     .Lskip_left2
    mov     %r12, %rsi
    imul    %r13, %rsi
    mov     %rdx, %rdi
    sub     %rsi, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_left2:

    // right
    mov     %r14, %rsi
    sub     $1, %rsi
    cmp     %rax, %rsi
    jle     .Lskip_right2
    mov     %r12, %rsi
    imul    %r13, %rsi
    mov     %rdx, %rdi
    add     %rsi, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_right2:

    // down
    test    %rbx, %rbx
    jle     .Lskip_down2
    mov     %rdx, %rdi
    sub     %r12, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_down2:

    // up
    mov     %r13, %rsi
    sub     $1, %rsi
    cmp     %rbx, %rsi
    jle     .Lskip_up2
    mov     %rdx, %rdi
    add     %r12, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_up2:

    // back
    test    %rcx, %rcx
    jle     .Lskip_back2
    mov     %rdx, %rdi
    sub     $1, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_back2:

    // front
    mov     %r12, %rsi
    sub     $1, %rsi
    cmp     %rcx, %rsi
    jle     .Lskip_front2
    mov     %rdx, %rdi
    add     $1, %rdi
    movsd   (%r8,%rdi,8), %xmm0
    subsd   %xmm0, %xmm3
.Lskip_front2:

    // store to q
    lea     (%r9,%rdx,8), %rsi
    movsd   %xmm3, (%rsi)

    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lloop_k2
    inc     %rbx
    cmp     %r13, %rbx
    jl      .Lloop_j2
    inc     %rax
    cmp     %r14, %rax
    jl      .Lloop_i2

    // Now compute p.q (dot product) into xmm6
    pxor    %xmm6, %xmm6
    xor     %eax, %eax
.Lloop_dot:
    movsd   (%r8,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6
    inc     %rax
    cmp     %r11, %rax
    jl      .Lloop_dot

    // alpha = rr / (p.q)
    movsd   %xmm7, %xmm0      // rr
    divsd   %xmm6, %xmm0      // alpha
    movsd   %xmm0, %xmm5      // save alpha

    // x = x + alpha * p
    xor     %eax, %eax
.Lloop_x_add:
    movsd   (%r15,%rax,8), %xmm1   // x[i]
    movsd   (%r8,%rax,8), %xmm2    // p[i]
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r15,%rax,8)
    inc     %rax
    cmp     %r11, %rax
    jl      .Lloop_x_add

    // r = r - alpha * q
    xor     %eax, %eax
.Lloop_r_sub:
    movsd   (%r10,%rax,8), %xmm1   // r[i]
    movsd   (%r9,%rax,8), %xmm2    // q[i]
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    inc     %rax
    cmp     %r11, %rax
    jl      .Lloop_r_sub

    // compute rr_new = r.r
    pxor    %xmm4, %xmm4
    xor     %eax, %eax
.Lloop_rr_new:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm4
    inc     %rax
    cmp     %r11, %rax
    jl      .Lloop_rr_new

    // beta = rr_new / rr
    movsd   %xmm4, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, %xmm6      // beta

    // p = r + beta * p
    xor     %eax, %eax
.Lloop_p_update:
    movsd   (%r10,%rax,8), %xmm1   // r[i]
    movsd   (%r8,%rax,8), %xmm2    // p[i]
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    inc     %rax
    cmp     %r11, %rax
    jl      .Lloop_p_update

    // rr = rr_new
    movsd   %xmm4, %xmm7

    dec     %rcx_iter
    jnz     .Liter_loop

.Lend:
    // return rr (in xmm7)
    movsd   %xmm7, %xmm0
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size cg, .-cg
