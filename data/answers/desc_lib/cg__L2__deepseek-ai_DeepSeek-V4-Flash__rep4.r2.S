    .text
    .globl cg
    .type cg, @function

// System V calling convention:
// rdi = nx, rsi = ny, rdx = nz, rcx = iters
// r8  = b, r9  = x, stack: work (at 8(%rsp) after return address)

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp                    // local storage (aligned to 16)

    // Save arguments
    mov     %rdi, %r12                   // nx
    mov     %rsi, %r13                   // ny
    mov     %rdx, %r14                   // nz
    mov     %rcx, %r15                   // iters
    mov     %r8, %rbx                    // b
    mov     %r9, %rcx                    // x
    mov     16(%rbp), %rdx               // work pointer

    // Compute total number of points: N = nx*ny*nz
    mov     %r12, %rax
    imul    %r13, %rax
    imul    %r14, %rax
    mov     %rax, -8(%rbp)               // N

    // Compute strides
    mov     %r13, %rax
    imul    %r14, %rax
    mov     %rax, -16(%rbp)              // stride_i = ny*nz
    mov     %r14, %rax
    mov     %rax, -24(%rbp)              // stride_j = nz

    // Set up pointers in work:
    // r = work, p = work+N, q = work+2N
    mov     %rdx, %rsi                   // r
    mov     -8(%rbp), %rax
    lea     (%rdx,%rax,8), %rdi          // p
    lea     (%rdi,%rax,8), %r8           // q

    // Save pointers to local storage
    mov     %rsi, -32(%rbp)              // r
    mov     %rdi, -40(%rbp)              // p
    mov     %r8, -48(%rbp)               // q

    // If iters == 0, handle specially
    test    %r15, %r15
    jnz     .L_init

    // iters == 0: compute r = b - A*x, then return r^T r
    // First compute q = A*x
    mov     %rcx, %rax                   // x
    mov     -48(%rbp), %r9               // q
    call    .compute_Ax

    // Now r = b - q, then compute r^T r
    mov     -32(%rbp), %rsi              // r
    xor     %r11d, %r11d                 // index
    vxorpd  %ymm0, %ymm0, %ymm0          // sum accumulator
.L_loop_iters0:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_iters0
    movsd   (%rbx,%r11,8), %xmm1         // b
    movsd   (%r9,%r11,8), %xmm2          // q
    subsd   %xmm2, %xmm1                 // r = b - q
    movsd   %xmm1, (%rsi,%r11,8)
    vfmadd231sd %xmm1, %xmm1, %xmm0
    inc     %r11
    jmp     .L_loop_iters0
.L_done_iters0:
    vmovsd  %xmm0, %xmm0, %xmm0
    jmp     .L_return

.L_init:
    // Initialize: q = A*x, r = b - q, p = r, compute rho = r^T r
    mov     %rcx, %rax                   // x
    mov     -48(%rbp), %r9               // q
    call    .compute_Ax

    // r = b - q, p = r
    mov     -32(%rbp), %rsi              // r
    mov     -40(%rbp), %rdi              // p
    xor     %r11d, %r11d                 // index
    vxorpd  %ymm0, %ymm0, %ymm0          // accumulator for rho
.L_loop_init:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_init
    movsd   (%rbx,%r11,8), %xmm1         // b
    movsd   (%r9,%r11,8), %xmm2          // q
    subsd   %xmm2, %xmm1                 // r
    movsd   %xmm1, (%rsi,%r11,8)
    movsd   %xmm1, (%rdi,%r11,8)
    vfmadd231sd %xmm1, %xmm1, %xmm0      // rho += r^2
    inc     %r11
    jmp     .L_loop_init
.L_done_init:
    movsd   %xmm0, -56(%rbp)             // save rho

    // Main CG loop
    mov     %r15, %r10                   // iteration counter
.L_cg_loop:
    test    %r10, %r10
    jz      .L_cg_done

    // Compute q = A*p
    mov     -40(%rbp), %rax              // p
    mov     -48(%rbp), %r9               // q
    call    .compute_Ax

    // Compute p^T q (denominator for alpha)
    vxorpd  %ymm0, %ymm0, %ymm0          // dot product accumulator
    xor     %r11d, %r11d
.L_loop_dot:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_dot
    mov     -40(%rbp), %rsi              // p
    mov     -48(%rbp), %rdi              // q
    vmovsd  (%rsi,%r11,8), %xmm1
    vmovsd  (%rdi,%r11,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    inc     %r11
    jmp     .L_loop_dot
.L_done_dot:
    // alpha = rho / (p^T q)
    movsd   -56(%rbp), %xmm1             // rho
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -64(%rbp)             // alpha

    // x += alpha * p
    xor     %r11d, %r11d
.L_loop_x:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_x
    movsd   (%rcx,%r11,8), %xmm0         // x
    movsd   -40(%rbp), %rsi              // p
    movsd   (%rsi,%r11,8), %xmm2
    vfmadd231sd -64(%rbp), %xmm2, %xmm0  // x += alpha*p
    movsd   %xmm0, (%rcx,%r11,8)
    inc     %r11
    jmp     .L_loop_x
.L_done_x:

    // r -= alpha * q
    xor     %r11d, %r11d
.L_loop_r:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_r
    mov     -32(%rbp), %rsi              // r
    movsd   (%rsi,%r11,8), %xmm0
    mov     -48(%rbp), %rdi              // q
    movsd   (%rdi,%r11,8), %xmm2
    vfnmadd231sd -64(%rbp), %xmm2, %xmm0 // r -= alpha*q
    movsd   %xmm0, (%rsi,%r11,8)
    inc     %r11
    jmp     .L_loop_r
.L_done_r:

    // Compute new_rho = r^T r
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r11d, %r11d
.L_loop_newrho:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_newrho
    mov     -32(%rbp), %rsi              // r
    movsd   (%rsi,%r11,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    inc     %r11
    jmp     .L_loop_newrho
.L_done_newrho:
    movsd   %xmm0, -72(%rbp)             // new_rho

    // beta = new_rho / old_rho
    movsd   -72(%rbp), %xmm1
    movsd   -56(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -80(%rbp)             // beta

    // p = r + beta * p
    xor     %r11d, %r11d
.L_loop_p:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_p
    mov     -40(%rbp), %rsi              // p
    movsd   (%rsi,%r11,8), %xmm0
    mov     -32(%rbp), %rdi              // r
    movsd   (%rdi,%r11,8), %xmm2
    vfmadd231sd -80(%rbp), %xmm0, %xmm2  // p = r + beta*p
    movsd   %xmm2, (%rsi,%r11,8)
    inc     %r11
    jmp     .L_loop_p
.L_done_p:

    // Update rho = new_rho
    movsd   -72(%rbp), %xmm0
    movsd   %xmm0, -56(%rbp)

    dec     %r10
    jmp     .L_cg_loop

.L_cg_done:
    // Compute final residual norm: r^T r
    mov     -32(%rbp), %rsi              // r
    xor     %r11d, %r11d
    vxorpd  %ymm0, %ymm0, %ymm0
.L_loop_final:
    mov     -8(%rbp), %rax
    cmp     %rax, %r11
    jge     .L_done_final
    movsd   (%rsi,%r11,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    inc     %r11
    jmp     .L_loop_final
.L_done_final:
    // Result already in xmm0 (scalar)

.L_return:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

// Helper: compute q = A*p where p is in rax, q is in r9
// Uses: rdi=nx, rsi=ny, rdx=nz, r11=i, r8=j, r9=k
.compute_Ax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r12                   // nx
    mov     %rsi, %r13                   // ny
    mov     %rdx, %r14                   // nz
    mov     %rax, %r15                   // p pointer
    // r9 already = q pointer

    // stride_i = ny*nz
    mov     %r13, %rax
    imul    %r14, %rax
    mov     %rax, %rbx                   // stride_i

    // stride_j = nz
    mov     %r14, %rcx                   // stride_j

    xor     %r11d, %r11d                 // i = 0
.L3_i:
    cmp     %r12, %r11
    jge     .L3_done_i
    xor     %r8d, %r8d                   // j = 0
.L3_j:
    cmp     %r13, %r8
    jge     .L3_next_i
    xor     %edx, %edx                   // k = 0
.L3_k:
    cmp     %r14, %rdx
    jge     .L3_next_j

    // Compute index = (i*ny + j)*nz + k
    mov     %r11, %rax
    imul    %r13, %rax
    add     %r8, %rax
    imul    %r14, %rax
    add     %rdx, %rax

    // q[index] = 6*p[index] - neighbors (with zero outside)
    movsd   (%r15,%rax,8), %xmm0
    mulsd   .L_six(%rip), %xmm0

    // Left i
    test    %r11, %r11
    jz      .L_no_li
    mov     %rax, %rsi
    sub     %rbx, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_li:
    // Right i
    lea     -1(%r12), %rsi
    cmp     %r11, %rsi
    jle     .L_no_ri
    mov     %rax, %rsi
    add     %rbx, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_ri:
    // Left j
    test    %r8, %r8
    jz      .L_no_lj
    mov     %rax, %rsi
    sub     %rcx, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_lj:
    // Right j
    lea     -1(%r13), %rsi
    cmp     %r8, %rsi
    jle     .L_no_rj
    mov     %rax, %rsi
    add     %rcx, %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_rj:
    // Left k
    test    %rdx, %rdx
    jz      .L_no_lk
    lea     -1(%rax), %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_lk:
    // Right k
    lea     -1(%r14), %rsi
    cmp     %rdx, %rsi
    jle     .L_no_rk
    lea     1(%rax), %rsi
    movsd   (%r15,%rsi,8), %xmm1
    subsd   %xmm1, %xmm0
.L_no_rk:

    movsd   %xmm0, (%r9,%rax,8)

    inc     %rdx
    jmp     .L3_k
.L3_next_j:
    inc     %r8
    jmp     .L3_j
.L3_next_i:
    inc     %r11
    jmp     .L3_i
.L3_done_i:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
.L_six:
    .double 6.0
.size cg, .-cg
