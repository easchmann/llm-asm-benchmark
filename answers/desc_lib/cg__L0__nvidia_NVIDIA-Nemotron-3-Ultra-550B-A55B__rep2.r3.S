/*
 * Conjugate Gradient implementation in x86-64 assembly (AVX2)
 * Function: double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 */

.section .rodata
.align 32
six:        .double 6.0

.section .text
.global cg
.type cg, @function

cg:
    // Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    // Stack alignment: after 6 pushes, rsp % 16 == 8 (correct for function entry)
    // Allocate local stack space for 7 doubles (56 bytes)
    sub     $56, %rsp
    // Offsets from %rsp:
    //   0: rr
    //   8: alpha
    //  16: beta
    //  24: denom (dot(p,q))
    //  32: rr_new
    //  40: iters (saved)
    //  48: unused

    // Load arguments (System V AMD64 ABI)
    // rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, work at 56(%rsp) after pushes
    mov     56(%rsp), %r10        // %r10 = work

    // Save parameters to callee-saved registers
    mov     %rdi, %r12            // %r12 = nx
    mov     %rsi, %r13            // %r13 = ny
    mov     %rdx, %r14            // %r14 = nz
    mov     %rcx, %r15            // %r15 = iters (will be used as loop counter)
    mov     %r8,  %rbx            // %rbx = b
    mov     %r9,  %rbp            // %rbp = x

    // Save iters to stack
    mov     %r15, 40(%rsp)

    // Compute n = nx * ny * nz
    mov     %r12, %rax
    imul    %r13, %rax
    imul    %r14, %rax
    mov     %rax, %r11            // %r11 = n

    // Compute stride_i = ny * nz
    mov     %r13, %rax
    imul    %r14, %rax
    mov     %rax, %r10            // %r10 = stride_i (reuse %r10)

    // Set up pointers into work array
    mov     56(%rsp), %r9         // %r9 = r_ptr = work
    lea     (%r9,%r11,8), %r8     // %r8 = p_ptr = work + n*8
    lea     (%r8,%r11,8), %rdi    // %rdi = q_ptr = work + 2*n*8

    // ------------------- APPLY 1: apply(x, q) -------------------
    // u = x (%rbp), v = q (%rdi)
    push    %r9
    push    %r8
    push    %r11
    mov     %rbp, %rsi            // %rsi = u_ptr = x
    // %rdi = v_ptr = q (already)

    xor     %r9, %r9              // i = 0
.apply1_loop_i:
    cmp     %r9, %r12
    jge     .apply1_end_i
    xor     %r8, %r8              // j = 0
.apply1_loop_j:
    cmp     %r8, %r13
    jge     .apply1_end_j
    // base = u + (i*stride_i + j*nz)*8
    mov     %r9, %rax
    imul    %r10, %rax            // rax = i*stride_i
    mov     %r8, %rcx
    imul    %r14, %rcx            // rcx = j*nz
    add     %rcx, %rax            // rax = i*stride_i + j*nz
    lea     (%rsi,%rax,8), %r11   // %r11 = base_u
    lea     (%rdi,%rax,8), %rax   // %rax = base_v
    xor     %rcx, %rcx            // k = 0
.apply1_loop_k:
    cmp     %rcx, %r14
    jge     .apply1_end_k
    vmovsd  (%r11,%rcx,8), %xmm0
    vmulsd  six(%rip), %xmm0, %xmm0   // s = 6*u_center

    test    %r9, %r9
    jz      .apply1_skip_im1
    mov     %r11, %rdx
    sub     %r10, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_im1:

    mov     %r12, %rdx
    dec     %rdx
    cmp     %r9, %rdx
    jge     .apply1_skip_ip1
    mov     %r11, %rdx
    add     %r10, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_ip1:

    test    %r8, %r8
    jz      .apply1_skip_jm1
    mov     %r11, %rdx
    sub     %r14, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_jm1:

    mov     %r13, %rdx
    dec     %rdx
    cmp     %r8, %rdx
    jge     .apply1_skip_jp1
    mov     %r11, %rdx
    add     %r14, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_jp1:

    test    %rcx, %rcx
    jz      .apply1_skip_km1
    vmovsd  -8(%r11,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_km1:

    mov     %r14, %rdx
    dec     %rdx
    cmp     %rcx, %rdx
    jge     .apply1_skip_kp1
    vmovsd  8(%r11,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply1_skip_kp1:

    vmovsd  %xmm0, (%rax,%rcx,8)
    inc     %rcx
    jmp     .apply1_loop_k
.apply1_end_k:
    inc     %r8
    jmp     .apply1_loop_j
.apply1_end_j:
    inc     %r9
    jmp     .apply1_loop_i
.apply1_end_i:
    pop     %r11
    pop     %r8
    pop     %r9
    // ------------------- END APPLY 1 -------------------

    // r = b - q (vectorized with AVX2, 4 doubles per iteration)
    xor     %rax, %rax
.sub_loop:
    cmp     %rax, %r11
    jge     .sub_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .sub_vec
.sub_scalar:
    vmovsd  (%rbx,%rax,8), %xmm0
    vsubsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %rax
    jmp     .sub_loop
.sub_vec:
    vmovupd (%rbx,%rax,8), %ymm0
    vsubpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax
    jmp     .sub_loop
.sub_done:

    // p = r (copy)
    xor     %rax, %rax
.copy_loop:
    cmp     %rax, %r11
    jge     .copy_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .copy_vec
.copy_scalar:
    vmovsd  (%r9,%rax,8), %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .copy_loop
.copy_vec:
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .copy_loop
.copy_done:

    // rr = dot(r, r)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.dot_loop:
    cmp     %rax, %r11
    jge     .dot_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .dot_vec
.dot_scalar:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .dot_loop
.dot_vec:
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .dot_loop
.dot_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsp)       // store rr

    // Main iteration loop
    xor     %r15, %r15          // it = 0 (use %r15 as loop counter)
.iter_loop:
    cmp     40(%rsp), %r15
    jge     .return_rr

    // ------------------- APPLY 2: apply(p, q) -------------------
    push    %r9
    push    %r8
    push    %r11
    mov     %r8, %rsi           // u = p
    // %rdi = q (v)

    xor     %r9, %r9
.apply2_loop_i:
    cmp     %r9, %r12
    jge     .apply2_end_i
    xor     %r8, %r8
.apply2_loop_j:
    cmp     %r8, %r13
    jge     .apply2_end_j
    mov     %r9, %rax
    imul    %r10, %rax
    mov     %r8, %rcx
    imul    %r14, %rcx
    add     %rcx, %rax
    lea     (%rsi,%rax,8), %r11
    lea     (%rdi,%rax,8), %rax
    xor     %rcx, %rcx
.apply2_loop_k:
    cmp     %rcx, %r14
    jge     .apply2_end_k
    vmovsd  (%r11,%rcx,8), %xmm0
    vmulsd  six(%rip), %xmm0, %xmm0
    test    %r9, %r9
    jz      .apply2_skip_im1
    mov     %r11, %rdx
    sub     %r10, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_im1:
    mov     %r12, %rdx
    dec     %rdx
    cmp     %r9, %rdx
    jge     .apply2_skip_ip1
    mov     %r11, %rdx
    add     %r10, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_ip1:
    test    %r8, %r8
    jz      .apply2_skip_jm1
    mov     %r11, %rdx
    sub     %r14, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_jm1:
    mov     %r13, %rdx
    dec     %rdx
    cmp     %r8, %rdx
    jge     .apply2_skip_jp1
    mov     %r11, %rdx
    add     %r14, %rdx
    vmovsd  (%rdx,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_jp1:
    test    %rcx, %rcx
    jz      .apply2_skip_km1
    vmovsd  -8(%r11,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_km1:
    mov     %r14, %rdx
    dec     %rdx
    cmp     %rcx, %rdx
    jge     .apply2_skip_kp1
    vmovsd  8(%r11,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.apply2_skip_kp1:
    vmovsd  %xmm0, (%rax,%rcx,8)
    inc     %rcx
    jmp     .apply2_loop_k
.apply2_end_k:
    inc     %r8
    jmp     .apply2_loop_j
.apply2_end_j:
    inc     %r9
    jmp     .apply2_loop_i
.apply2_end_i:
    pop     %r11
    pop     %r8
    pop     %r9
    // ------------------- END APPLY 2 -------------------

    // dot(p, q) -> denom
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.dotpq_loop:
    cmp     %rax, %r11
    jge     .dotpq_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .dotpq_vec
.dotpq_scalar:
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .dotpq_loop
.dotpq_vec:
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  (%rdi,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .dotpq_loop
.dotpq_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsp)     // denom

    // alpha = rr / denom
    vmovsd  (%rsp), %xmm0       // rr
    vdivsd  24(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsp)      // alpha

    // x += alpha * p
    vbroadcastsd 8(%rsp), %ymm1
    xor     %rax, %rax
.axpy_x_loop:
    cmp     %rax, %r11
    jge     .axpy_x_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .axpy_x_vec
.axpy_x_scalar:
    vmovsd  (%rbp,%rax,8), %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp,%rax,8)
    inc     %rax
    jmp     .axpy_x_loop
.axpy_x_vec:
    vmovupd (%rbp,%rax,8), %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)
    add     $4, %rax
    jmp     .axpy_x_loop
.axpy_x_done:

    // r -= alpha * q
    xor     %rax, %rax
.axpy_r_loop:
    cmp     %rax, %r11
    jge     .axpy_r_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .axpy_r_vec
.axpy_r_scalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    inc     %rax
    jmp     .axpy_r_loop
.axpy_r_vec:
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%rdi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    add     $4, %rax
    jmp     .axpy_r_loop
.axpy_r_done:

    // rr_new = dot(r, r)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.dotr_loop:
    cmp     %rax, %r11
    jge     .dotr_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .dotr_vec
.dotr_scalar:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .dotr_loop
.dotr_vec:
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .dotr_loop
.dotr_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)     // rr_new

    // beta = rr_new / rr
    vmovsd  32(%rsp), %xmm0     // rr_new
    vdivsd  (%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsp)     // beta

    // rr = rr_new
    vmovsd  32(%rsp), %xmm0
    vmovsd  %xmm0, (%rsp)

    // p = r + beta * p
    vbroadcastsd 16(%rsp), %ymm1
    xor     %rax, %rax
.axpy_p_loop:
    cmp     %rax, %r11
    jge     .axpy_p_done
    lea     4(%rax), %rdx
    cmp     %rdx, %r11
    jl      .axpy_p_vec
.axpy_p_scalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .axpy_p_loop
.axpy_p_vec:
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .axpy_p_loop
.axpy_p_done:

    inc     %r15
    jmp     .iter_loop

.return_rr:
    vmovsd  (%rsp), %xmm0       // return rr in xmm0
    // Epilogue
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size cg, .-cg
