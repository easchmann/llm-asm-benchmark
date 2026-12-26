        .text
        .globl jacobi2d
        .type jacobi2d, @function
jacobi2d:
        // Save callee-saved registers
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        // Load arguments
        mov     %rdi, %rbx      // tsteps
        mov     %rsi, %r12      // n
        mov     %rdx, %r13      // A
        mov     %rcx, %r14      // B

        // r9 = n * 8 (row size in bytes)
        mov     %r12, %r9
        shl     $3, %r9

        // r8 = n - 2 (max interior index)
        lea     -2(%r12), %r8

        // Load constant 0.2
        movsd   .LC0(%rip), %xmm8

.L_tstep_loop:
        test    %rbx, %rbx
        jz      .L_done

        // ---------- B update: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
        mov     $1, %rcx                // i = 1
        lea     (%r13,%r9), %r10        // A_row = A + 1*row_bytes
        lea     (%r14,%r9), %r11        // B_row = B + 1*row_bytes
        mov     %r13, %rsi              // A_prev = A (row 0)
        lea     (%r13,%r9,2), %rdi      // A_next = A + 2*row_bytes

.L_loop_i_B:
        cmp     %r8, %rcx
        jg      .L_end_loop_i_B

        mov     $1, %rdx                // j = 1
.L_loop_j_B:
        cmp     %r8, %rdx
        jg      .L_next_i_B

        // sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
        movsd   (%r10,%rdx,8), %xmm0    // A[i][j]
        addsd   -8(%r10,%rdx,8), %xmm0  // A[i][j-1]
        addsd   8(%r10,%rdx,8), %xmm0   // A[i][j+1]
        addsd   (%rsi,%rdx,8), %xmm0    // A[i-1][j]
        addsd   (%rdi,%rdx,8), %xmm0    // A[i+1][j]
        mulsd   %xmm8, %xmm0            // * 0.2
        movsd   %xmm0, (%r11,%rdx,8)    // B[i][j] = result

        inc     %rdx
        jmp     .L_loop_j_B

.L_next_i_B:
        inc     %rcx
        add     %r9, %r10
        add     %r9, %r11
        add     %r9, %rsi
        add     %r9, %rdi
        jmp     .L_loop_i_B

.L_end_loop_i_B:

        // ---------- A update: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
        mov     $1, %rcx                // i = 1
        lea     (%r13,%r9), %r10        // A_row = A + 1*row_bytes
        lea     (%r14,%r9), %r11        // B_row = B + 1*row_bytes
        mov     %r14, %rsi              // B_prev = B (row 0)
        lea     (%r14,%r9,2), %rdi      // B_next = B + 2*row_bytes

.L_loop_i_A:
        cmp     %r8, %rcx
        jg      .L_end_loop_i_A

        mov     $1, %rdx                // j = 1
.L_loop_j_A:
        cmp     %r8, %rdx
        jg      .L_next_i_A

        // sum = B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]
        movsd   (%r11,%rdx,8), %xmm0    // B[i][j]
        addsd   -8(%r11,%rdx,8), %xmm0  // B[i][j-1]
        addsd   8(%r11,%rdx,8), %xmm0   // B[i][j+1]
        addsd   (%rsi,%rdx,8), %xmm0    // B[i-1][j]
        addsd   (%rdi,%rdx,8), %xmm0    // B[i+1][j]
        mulsd   %xmm8, %xmm0            // * 0.2
        movsd   %xmm0, (%r10,%rdx,8)    // A[i][j] = result

        inc     %rdx
        jmp     .L_loop_j_A

.L_next_i_A:
        inc     %rcx
        add     %r9, %r10
        add     %r9, %r11
        add     %r9, %rsi
        add     %r9, %rdi
        jmp     .L_loop_i_A

.L_end_loop_i_A:

        dec     %rbx
        jmp     .L_tstep_loop

.L_done:
        // Restore callee-saved registers
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .double 0.2
