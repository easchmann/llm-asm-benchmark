.section .rodata
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.global lu
.type lu, @function
lu:
    // Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments: rdi = n, rsi = A, rdx = ipiv
    movq %rdi, %rbx        // n
    movq %rsi, %r13        // A base
    movq %rdx, %r14        // ipiv base

    // Compute row stride in bytes: n * 8
    movq %rbx, %r11
    salq $3, %r11          // r11 = stride = n*8

    xorq %r12, %r12        // k = 0
    xorq %r9, %r9          // info = 0

.L_outer_loop:
    cmpq %rbx, %r12
    jge .L_outer_end

    // col_base = A + k*8
    leaq (%r13,%r12,8), %r15

    // Pivot search: find p in [k, n-1] maximizing |A[i*n+k]|
    movq %r12, %r8         // p = k

    // Load |A[k*n+k]|
    movq %r12, %rax
    imulq %r11, %rax       // rax = k * stride
    addq %r15, %rax        // address of A[k*n+k]
    vmovsd (%rax), %xmm0
    vandpd .L_abs_mask(%rip), %xmm0, %xmm0   // max_val = |A[k*n+k]|

    // Loop i = k+1 .. n-1
    leaq 1(%r12), %rax     // i = k+1
    cmpq %rbx, %rax
    jge .L_pivot_done

.L_pivot_loop:
    movq %rax, %rcx
    imulq %r11, %rcx       // rcx = i * stride
    addq %r15, %rcx        // address of A[i*n+k]
    vmovsd (%rcx), %xmm1
    vandpd .L_abs_mask(%rip), %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe .L_not_max
    vmovapd %xmm1, %xmm0
    movq %rax, %r8         // p = i
.L_not_max:
    incq %rax
    cmpq %rbx, %rax
    jl .L_pivot_loop

.L_pivot_done:
    // Store pivot index
    movq %r8, (%r14,%r12,8)

    // Check if pivot is zero
    movq %r8, %rax
    imulq %r11, %rax
    addq %r15, %rax
    vmovsd (%rax), %xmm1
    vxorpd %xmm0, %xmm0, %xmm0   // xmm0 = 0.0
    vucomisd %xmm0, %xmm1
    je .L_zero_pivot

    // Non-zero pivot
    // Swap rows if p != k
    cmpq %r12, %r8
    je .L_no_swap

    // Row k base = A + k*stride
    movq %r12, %rdi
    imulq %r11, %rdi
    addq %r13, %rdi
    // Row p base = A + p*stride
    movq %r8, %rsi
    imulq %r11, %rsi
    addq %r13, %rsi

    xorq %rax, %rax        // j = 0
.L_swap_loop:
    cmpq %rbx, %rax
    jge .L_swap_done
    movq %rbx, %rcx
    subq %rax, %rcx        // rcx = n - j
    cmpq $4, %rcx
    jl .L_swap_scalar

    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd %ymm0, (%rsi,%rax,8)
    vmovupd %ymm1, (%rdi,%rax,8)
    addq $4, %rax
    jmp .L_swap_loop

.L_swap_scalar:
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd %xmm0, (%rsi,%rax,8)
    vmovsd %xmm1, (%rdi,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jl .L_swap_scalar
.L_swap_done:

.L_no_swap:
    // Scale column k for i = k+1 .. n-1
    // Pivot value at A[k*n+k] = col_base + k*stride
    movq %r12, %rax
    imulq %r11, %rax
    addq %r15, %rax
    vmovsd (%rax), %xmm0   // pivot

    leaq 1(%r12), %rax     // i = k+1
    cmpq %rbx, %rax
    jge .L_scale_done
.L_scale_loop:
    movq %rax, %rcx
    imulq %r11, %rcx
    addq %r15, %rcx        // address of A[i*n+k]
    vmovsd (%rcx), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    incq %rax
    cmpq %rbx, %rax
    jl .L_scale_loop
.L_scale_done:
    jmp .L_after_pivot_check

.L_zero_pivot:
    testq %r9, %r9
    jnz .L_after_pivot_check
    leaq 1(%r12), %r9      // info = k+1

.L_after_pivot_check:
    // Rank-1 update
    // n_cols = n - k - 1
    movq %rbx, %rbp
    subq %r12, %rbp
    decq %rbp              // n_cols = n - k - 1
    jle .L_update_done

    // row_k_start = col_base + k*stride + 8
    movq %r12, %rax
    imulq %r11, %rax
    addq %r15, %rax
    addq $8, %rax
    movq %rax, %r10        // row_k_start

    // i loop
    leaq 1(%r12), %rax     // i = k+1
.L_update_i_loop:
    // factor = A[i*n+k] = col_base + i*stride
    movq %rax, %rcx
    imulq %r11, %rcx
    addq %r15, %rcx
    vmovsd (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0

    // row_i_start = factor_addr + 8
    leaq 8(%rcx), %rsi

    // Vectorized j loop
    xorq %rdx, %rdx        // j_offset = 0
    movq %rbp, %rcx        // remaining columns
.L_update_j_vec:
    cmpq $4, %rcx
    jl .L_update_j_scalar

    vmovupd (%r10,%rdx,8), %ymm1
    vmovupd (%rsi,%rdx,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq $4, %rdx
    subq $4, %rcx
    jmp .L_update_j_vec

.L_update_j_scalar:
    testq %rcx, %rcx
    jz .L_update_i_next
    vmovsd (%r10,%rdx,8), %xmm1
    vmovsd (%rsi,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vsubsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rdx,8)
    incq %rdx
    decq %rcx
    jmp .L_update_j_scalar

.L_update_i_next:
    incq %rax
    cmpq %rbx, %rax
    jl .L_update_i_loop

.L_update_done:
    incq %r12
    jmp .L_outer_loop

.L_outer_end:
    movq %r9, %rax         // return info
    vzeroupper
    // Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
