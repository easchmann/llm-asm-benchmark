.section .rodata
.align 16
.LCabs:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl lu
.type lu, @function
lu:
    // Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Arguments: rdi = n, rsi = A, rdx = ipiv
    mov %rdi, %rbx          // n
    mov %rsi, %r12          // A (base)
    mov %rdx, %r13          // ipiv

    // Compute n8 = n * 8
    mov %rbx, %r10
    shl $3, %r10            // r10 = n*8

    // Load absolute value mask into xmm14
    movapd .LCabs(%rip), %xmm14

    xor %r15, %r15          // info = 0
    xor %r14, %r14          // k = 0

.L_k_loop:
    cmp %r14, %rbx
    jge .L_end_k_loop       // if k >= n, exit

    // --- Pivot search for column k ---
    // max_index = k
    mov %r14, %r9           // max_index = k

    // Compute k8 = k*8
    mov %r14, %r11
    shl $3, %r11            // r11 = k*8

    // Address of A[k][k] = A + k*n8 + k8
    mov %r14, %rax
    imul %r10, %rax         // rax = k * n8
    lea (%r12,%rax), %r8
    add %r11, %r8           // r8 = &A[k][k]

    // Load |A[k][k]| into xmm1 (max_val)
    movsd (%r8), %xmm1
    andpd %xmm14, %xmm1

    // Initialize i = k+1, address of A[i][k] = r8 + n8
    lea 1(%r14), %rcx       // i = k+1
    lea (%r8,%r10), %r8     // r8 = &A[k+1][k]

.L_pivot_loop:
    cmp %rcx, %rbx
    jge .L_pivot_done       // if i >= n, done

    movsd (%r8), %xmm0
    andpd %xmm14, %xmm0     // |A[i][k]|

    // Compare xmm0 (new) with xmm1 (max): if new > max, update
    ucomisd %xmm1, %xmm0    // compares xmm0 - xmm1
    ja .L_update_pivot      // jump if xmm0 > xmm1 (CF=0, ZF=0)

.L_pivot_next:
    inc %rcx
    add %r10, %r8
    jmp .L_pivot_loop

.L_update_pivot:
    movapd %xmm0, %xmm1     // new max_val
    mov %rcx, %r9           // new max_index
    jmp .L_pivot_next

.L_pivot_done:
    // Store pivot index
    mov %r9, (%r13,%r14,8)  // ipiv[k] = p

    // Check if A[p][k] != 0
    // Compute address of A[p][k] = A + p*n8 + k8
    mov %r9, %rax
    imul %r10, %rax         // rax = p * n8
    lea (%r12,%rax), %r8
    add %r11, %r8           // r8 = &A[p][k]

    movsd (%r8), %xmm0
    xorpd %xmm1, %xmm1      // xmm1 = 0
    ucomisd %xmm1, %xmm0
    je .L_zero_pivot

    // --- Non-zero pivot ---
    // Swap rows k and p if p != k
    cmp %r9, %r14
    je .L_no_swap

    // Row k start: A + k*n8
    mov %r14, %rax
    imul %r10, %rax
    add %r12, %rax          // rax = row_k_start
    // Row p start: A + p*n8
    mov %r9, %rcx
    imul %r10, %rcx
    add %r12, %rcx          // rcx = row_p_start

    xor %rdx, %rdx          // j = 0
.L_swap_loop:
    cmp %rdx, %rbx
    jge .L_swap_done
    lea 4(%rdx), %rsi       // rsi = j+4
    cmp %rbx, %rsi          // compare n with j+4
    jb .L_swap_vector       // if n >= j+4, use vector (4 elements)
    // Scalar swap
    movsd (%rax,%rdx,8), %xmm0
    movsd (%rcx,%rdx,8), %xmm1
    movsd %xmm0, (%rcx,%rdx,8)
    movsd %xmm1, (%rax,%rdx,8)
    inc %rdx
    jmp .L_swap_loop

.L_swap_vector:
    // Vector swap (4 doubles)
    vmovupd (%rax,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vmovupd %ymm0, (%rcx,%rdx,8)
    vmovupd %ymm1, (%rax,%rdx,8)
    add $4, %rdx
    jmp .L_swap_loop

.L_swap_done:

.L_no_swap:
    // Divide column k for i = k+1 .. n-1
    // A[k][k] is at row_k_start + k8
    mov %r14, %rax
    imul %r10, %rax
    add %r12, %rax          // rax = row_k_start
    add %r11, %rax          // rax = &A[k][k]
    movsd (%rax), %xmm2     // divisor = A[k][k]

    // Address of A[k+1][k] = rax + n8
    lea (%rax,%r10), %r8
    lea 1(%r14), %rcx       // i = k+1
.L_div_loop:
    cmp %rcx, %rbx
    jge .L_div_done
    movsd (%r8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r8)
    add %r10, %r8
    inc %rcx
    jmp .L_div_loop
.L_div_done:
    jmp .L_do_update

.L_zero_pivot:
    cmp $0, %r15
    jne .L_do_update
    lea 1(%r14), %r15       // info = k+1

.L_do_update:
    // Rank-1 update: for i = k+1 .. n-1, j = k+1 .. n-1
    // A[i][j] -= A[i][k] * A[k][j]

    // row_k_start = A + k*n8
    mov %r14, %rax
    imul %r10, %rax
    add %r12, %rax          // rax = row_k_start

    lea 1(%r14), %rcx       // i = k+1
.L_update_i_loop:
    cmp %rcx, %rbx
    jge .L_update_done

    // row_i_start = A + i*n8
    mov %rcx, %r8
    imul %r10, %r8
    add %r12, %r8           // r8 = row_i_start

    // Load A[i][k] and broadcast
    lea (%r8,%r11), %rsi    // rsi = &A[i][k]
    movsd (%rsi), %xmm5
    vbroadcastsd %xmm5, %ymm2

    // Inner loop over j
    mov %r14, %rdx
    inc %rdx                // j = k+1
.L_update_j_loop:
    cmp %rdx, %rbx
    jge .L_update_j_done
    lea 4(%rdx), %rsi       // rsi = j+4
    cmp %rbx, %rsi          // compare n with j+4
    jb .L_update_vector     // if n >= j+4, use vector (4 elements)
    // Scalar update
    movsd (%rax,%rdx,8), %xmm3    // A[k][j]
    movsd (%r8,%rdx,8), %xmm4     // A[i][j]
    mulsd %xmm5, %xmm3            // xmm3 = A[i][k] * A[k][j]
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rdx,8)
    inc %rdx
    jmp .L_update_j_loop

.L_update_vector:
    // Vector update (4 doubles)
    vmovupd (%rax,%rdx,8), %ymm3   // A[k][j..j+3]
    vmovupd (%r8,%rdx,8), %ymm4    // A[i][j..j+3]
    vmulpd %ymm3, %ymm2, %ymm3     // ymm3 = A[i][k] * A[k][j..j+3]
    vsubpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rdx,8)
    add $4, %rdx
    jmp .L_update_j_loop

.L_update_j_done:
    inc %rcx
    jmp .L_update_i_loop

.L_update_done:

.L_next_k:
    inc %r14
    jmp .L_k_loop

.L_end_k_loop:
    // Return info
    mov %r15, %rax

    // Epilogue
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size lu, .-lu
