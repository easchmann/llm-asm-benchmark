        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
        push    rbp
        mov     rbp, rsp
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8          // align stack

        mov     r12, rdi        // tsteps
        mov     r13, rsi        // n
        mov     r14, rdx        // A
        mov     r15, rcx        // B

        // Precompute: n-2 (number of interior rows/cols)
        lea     rbx, [r13-2]    // interior count

        // Loop over tsteps
.Ltloop:
        test    r12, r12
        jz      .Ldone

        // ----- B = 0.2*(A + up + down + left + right) for interior -----
        // For all interior rows i = 1 .. n-2
        // For j = 1 .. n-2 (in chunks of 4 doubles)
        mov     rax, 1                  // i = 1
.LB_row_loop:
        cmp     rax, rbx                // if i >= n-1, exit row loop (since n-2 is max)
        jge     .LB_done

        // Compute pointers for this row:
        // A[i*n + j], B[i*n + j]
        imul    r10, rax, r13           // i*n
        lea     r8,  [r14 + r10*8]      // A + i*n*8
        lea     r9,  [r15 + r10*8]      // B + i*n*8

        // Also need up/down rows: (i-1)*n, (i+1)*n
        lea     r11, [r10 + r13]        // (i+1)*n
        sub     r10, r13                // (i-1)*n

        mov     rcx, 1                  // j = 1
.LB_col_loop:
        cmp     rcx, rbx                // if j >= n-1, done cols
        jge     .LB_row_next

        // Check if we can process 4 doubles (j+3 <= n-2)
        lea     rdx, [rcx+3]
        cmp     rdx, rbx
        jg      .LB_scalar

        // Vector path: load 4 doubles from A[i][j..j+3]
        vmovupd ymm0, [r8  + rcx*8]     // A[i][j..j+3]
        vmovupd ymm1, [r8  + rcx*8 - 8] // A[i][j-1..j+2]
        vmovupd ymm2, [r8  + rcx*8 + 8] // A[i][j+1..j+4]
        vmovupd ymm3, [r14 + r10*8 + rcx*8] // A[i-1][j..j+3]
        vmovupd ymm4, [r14 + r11*8 + rcx*8] // A[i+1][j..j+3]

        vaddpd  ymm0, ymm0, ymm1
        vaddpd  ymm0, ymm0, ymm2
        vaddpd  ymm0, ymm0, ymm3
        vaddpd  ymm0, ymm0, ymm4
        vmulpd  ymm0, ymm0, [.Lcoeff]   // multiply by 0.2

        vmovupd [r9 + rcx*8], ymm0      // B[i][j..j+3] = ...

        add     rcx, 4
        jmp     .LB_col_loop

.LB_scalar:
        // Scalar path for remaining single element(s)
        mov     rdx, rcx
.LB_scalar_loop:
        cmp     rdx, rbx
        jge     .LB_row_next

        // B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
        //             + A[i-1][j] + A[i+1][j])
        movsd   xmm0, [r8  + rdx*8]
        addsd   xmm0, [r8  + rdx*8 - 8]
        addsd   xmm0, [r8  + rdx*8 + 8]
        addsd   xmm0, [r14 + r10*8 + rdx*8]
        addsd   xmm0, [r14 + r11*8 + rdx*8]
        mulsd   xmm0, [.Lcoeff_s]

        movsd   [r9 + rdx*8], xmm0
        inc     rdx
        jmp     .LB_scalar_loop

.LB_row_next:
        inc     rax
        jmp     .LB_row_loop

.LB_done:

        // ----- A = 0.2*(B + up + down + left + right) for interior -----
        // (same structure but swap A and B)
        mov     rax, 1
.LA_row_loop:
        cmp     rax, rbx
        jge     .LA_done

        imul    r10, rax, r13           // i*n
        lea     r8,  [r15 + r10*8]      // B + i*n*8
        lea     r9,  [r14 + r10*8]      // A + i*n*8

        lea     r11, [r10 + r13]        // (i+1)*n
        sub     r10, r13                // (i-1)*n

        mov     rcx, 1
.LA_col_loop:
        cmp     rcx, rbx
        jge     .LA_row_next

        lea     rdx, [rcx+3]
        cmp     rdx, rbx
        jg      .LA_scalar

        // Vector path: 4 doubles
        vmovupd ymm0, [r8  + rcx*8]     // B[i][j..j+3]
        vmovupd ymm1, [r8  + rcx*8 - 8] // B[i][j-1..j+2]
        vmovupd ymm2, [r8  + rcx*8 + 8] // B[i][j+1..j+4]
        vmovupd ymm3, [r15 + r10*8 + rcx*8] // B[i-1][j..j+3]
        vmovupd ymm4, [r15 + r11*8 + rcx*8] // B[i+1][j..j+3]

        vaddpd  ymm0, ymm0, ymm1
        vaddpd  ymm0, ymm0, ymm2
        vaddpd  ymm0, ymm0, ymm3
        vaddpd  ymm0, ymm0, ymm4
        vmulpd  ymm0, ymm0, [.Lcoeff]

        vmovupd [r9 + rcx*8], ymm0

        add     rcx, 4
        jmp     .LA_col_loop

.LA_scalar:
        mov     rdx, rcx
.LA_scalar_loop:
        cmp     rdx, rbx
        jge     .LA_row_next

        movsd   xmm0, [r8  + rdx*8]
        addsd   xmm0, [r8  + rdx*8 - 8]
        addsd   xmm0, [r8  + rdx*8 + 8]
        addsd   xmm0, [r15 + r10*8 + rdx*8]
        addsd   xmm0, [r15 + r11*8 + rdx*8]
        mulsd   xmm0, [.Lcoeff_s]

        movsd   [r9 + rdx*8], xmm0
        inc     rdx
        jmp     .LA_scalar_loop

.LA_row_next:
        inc     rax
        jmp     .LA_row_loop

.LA_done:

        dec     r12
        jmp     .Ltloop

.Ldone:
        add     rsp, 8
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        pop     rbp
        ret

        .section .rodata
        .align 32
.Lcoeff:
        .double 0.2, 0.2, 0.2, 0.2
.Lcoeff_s:
        .double 0.2
        .size   jacobi2d, .-jacobi2d
