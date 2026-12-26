.text
.globl lu
.type lu, @function

lu:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments: n in %rdi, A in %rsi, ipiv in %rdx
    movq    %rdi, %r12            // %r12 = n
    movq    %rdi, %r13
    shlq    $3, %r13              // %r13 = row_stride = n * 8
    xorq    %r10, %r10            // %r10 = info = 0
    xorq    %rbx, %rbx            // %rbx = k = 0

    // Set up absolute value mask (sign bit cleared) in %xmm14
    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm14          // %xmm14[63:0] = mask, [127:64] = 0

outer_loop:
    cmpq    %rbx, %r12
    jge     end_outer

    // ------------------- Pivot search -------------------
    // row_k_start = A + k * row_stride
    movq    %rsi, %r14
    imulq   %rbx, %r13, %rax      // %rax = k * row_stride
    addq    %rax, %r14            // %r14 = row_k_start

    // Load |A[k][k]| as initial max_val
    leaq    (%r14, %rbx, 8), %rax // %rax = &A[k][k]
    vmovsd  (%rax), %xmm0
    vandpd  %xmm14, %xmm0, %xmm0  // %xmm0 = max_val = |A[k][k]|
    movq    %rbx, %rdi            // %rdi = p = k

    // Loop i = k+1 .. n-1
    leaq    1(%rbx), %rcx         // %rcx = i = k+1
    leaq    (%r14, %r13, 1), %rax // %rax = row_k_start + row_stride
    leaq    (%rax, %rbx, 8), %rax // %rax = &A[k+1][k]

pivot_loop:
    cmpq    %rcx, %r12
    jge     pivot_done
    vmovsd  (%rax), %xmm1
    vandpd  %xmm14, %xmm1, %xmm1  // %xmm1 = |A[i][k]|
    // Compare current (xmm1) with max_val (xmm0): want strictly greater
    vcomisd %xmm0, %xmm1          // compares xmm1 - xmm0
    jbe     not_greater
    vmovsd  %xmm1, %xmm0          // max_val = current
    movq    %rcx, %rdi            // p = i
not_greater:
    addq    %r13, %rax            // next row
    incq    %rcx
    jmp     pivot_loop
pivot_done:

    // Store pivot index
    movq    %rdi, (%rdx, %rbx, 8)

    // Check if pivot is zero
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0          // compare max_val with 0
    je      pivot_zero

    // ------------------- Non-zero pivot -------------------
    // Swap rows k and p if k != p
    cmpq    %rdi, %rbx
    je      no_swap

    // row_p_start = A + p * row_stride
    movq    %rsi, %rax
    imulq   %rdi, %r13, %rcx
    addq    %rcx, %rax            // %rax = row_p_start

    movq    %r14, %r8             // %r8 = row_k_start
    movq    %rax, %r9             // %r9 = row_p_start
    leaq    (%r14, %r13, 1), %r11 // %r11 = end of row k (exclusive)

    // Vectorized swap (4 doubles per iteration)
swap_vec_loop:
    cmpq    %r8, %r11
    jge     swap_vec_done
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    jmp     swap_vec_loop
swap_vec_done:
    // Scalar remainder
swap_scalar_loop:
    cmpq    %r8, %r11
    jge     swap_done
    vmovsd  (%r8), %xmm0
    vmovsd  (%r9), %xmm1
    vmovsd  %xmm1, (%r8)
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    jmp     swap_scalar_loop
swap_done:
no_swap:

    // Divide column k for rows i = k+1 .. n-1 by A[k][k]
    leaq    (%r14, %rbx, 8), %rax
    vmovsd  (%rax), %xmm0         // %xmm0 = pivot value

    leaq    (%r14, %r13, 1), %r15 // %r15 = row_i_start (i = k+1)
    leaq    1(%rbx), %rcx         // %rcx = i = k+1
div_loop:
    cmpq    %rcx, %r12
    jge     div_done
    leaq    (%r15, %rbx, 8), %rax // &A[i][k]
    vmovsd  (%rax), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1   // xmm1 = xmm1 / xmm0
    vmovsd  %xmm1, (%rax)
    addq    %r13, %r15
    incq    %rcx
    jmp     div_loop
div_done:

    jmp     do_update

    // ------------------- Zero pivot -------------------
pivot_zero:
    testq   %r10, %r10
    jnz     skip_info
    leaq    1(%rbx), %r10         // info = k+1
skip_info:
    // fall through to update

    // ------------------- Rank-1 update -------------------
do_update:
    // For each i = k+1 .. n-1
    leaq    (%r14, %r13, 1), %r15 // %r15 = row_i_start (i = k+1)
    leaq    1(%rbx), %rcx         // %rcx = i = k+1
update_i_loop:
    cmpq    %rcx, %r12
    jge     update_i_done

    // Load factor = A[i][k]
    leaq    (%r15, %rbx, 8), %rax
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm2     // broadcast factor to ymm2

    // Vector loop over j = k+1 .. n-1 step 4
    leaq    (%r15, %rbx, 8), %r9
    addq    $8, %r9               // %r9 = &A[i][k+1]
    leaq    (%r14, %rbx, 8), %r11
    addq    $8, %r11              // %r11 = &A[k][k+1]

    movq    %r12, %r8
    subq    %rbx, %r8
    decq    %r8                   // %r8 = n - k - 1
    shrq    $2, %r8               // number of full vectors
    testq   %r8, %r8
    jz      update_scalar
update_vec_loop:
    vmovupd (%r9), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $32, %r11
    decq    %r8
    jnz     update_vec_loop

    // Scalar remainder
update_scalar:
    leaq    (%r15, %r13, 1), %rax // end of row i
scalar_loop:
    cmpq    %r9, %rax
    jge     scalar_done
    vmovsd  (%r9), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $8, %r11
    jmp     scalar_loop
scalar_done:

    addq    %r13, %r15
    incq    %rcx
    jmp     update_i_loop
update_i_done:

    // Next k
    incq    %rbx
    jmp     outer_loop

end_outer:
    movq    %r10, %rax            // return info

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
