        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
        push    rbp
        mov     rbp, rsp
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 8

        mov     r12, rdi        // tsteps
        mov     r13, rsi        // n
        mov     r14, rdx        // A
        mov     r15, rcx        // B

        // Number of interior rows/cols = n-2
        mov     rbx, r13
        sub     rbx, 2

.Ltloop:
        test    r12, r12
        jz      .Ldone

        // ----- B = 0.2*(A + left + right + up + down) -----
        mov     rax, 1
.LB_row_loop:
        cmp     rax, rbx
        jge     .LB_done

        // r10 = i*n
        mov     r10, rax
        imul    r10, r13

        // r8 = A + i*n*8
        mov     r8, r10
        shl     r8, 3
        add     r8, r14

        // r9 = B + i*n*8
        mov     r9, r10
        shl     r9, 3
        add     r9, r15

        // r11 = (i+1)*n
        mov     r11, r10
        add     r11, r13

        // r10 = (i-1)*n
        sub     r10, r13

        mov     rcx, 1
.LB_col_loop:
        cmp     rcx, rbx
        jge     .LB_row_next

        // check if we can do vector of 4
        mov     rdx, rcx
        add     rdx, 3
        cmp     rdx, rbx
        jg      .LB_scalar

        // vector path - process 4 elements at once
        vmovupd ymm0, [r8 + rcx*8]        // A[i][j..j+3]
        vmovupd ymm1, [r8 + rcx*8 - 8]    // A[i][j-1..j+2]
        vmovupd ymm2, [r8 + rcx*8 + 8]    // A[i][j+1..j+4]
        
        // A[i-1][j..j+3]
        mov     rdx, rcx
        imul    rdx, 8
        add     rdx, r10
        imul    rdx, 8
        add     rdx, r14
        vmovupd ymm3, [rdx]
        
        // A[i+1][j..j+3]
        mov     rdx, rcx
        imul    rdx, 8
        add     rdx, r11
        imul    rdx, 8
        add     rdx, r14
        vmovupd ymm4, [rdx]

        vaddpd  ymm0, ymm0, ymm1
        vaddpd  ymm0, ymm0, ymm2
        vaddpd  ymm0, ymm0, ymm3
        vaddpd  ymm0, ymm0, ymm4
        vmulpd  ymm0, ymm0, [rip+.Lcoeff]

        vmovupd [r9 + rcx*8], ymm0

        add     rcx, 4
        jmp     .LB_col_loop

.LB_scalar:
        mov     rdx, rcx
.LB_scalar_loop:
        cmp     rdx, rbx
        jge     .LB_row_next

        movsd   xmm0, [r8 + rdx*8]
        addsd   xmm0, [r8 + rdx*8 - 8]
        addsd   xmm0, [r8 + rdx*8 + 8]
        mov     rax, rdx
        imul    rax, 8
        addsd   xmm0, [r14 + r10*8 + rax]
        addsd   xmm0, [r14 + r11*8 + rax]
        mulsd   xmm0, [rip+.Lcoeff_s]

        movsd   [r9 + rdx*8], xmm0
        inc     rdx
        jmp     .LB_scalar_loop

.LB_row_next:
        inc     rax
        jmp     .LB_row_loop

.LB_done:

        // ----- A = 0.2*(B + left + right + up + down) -----
        mov     rax, 1
.LA_row_loop:
        cmp     rax, rbx
        jge     .LA_done

        // r10 = i*n
        mov     r10, rax
        imul    r10, r13

        // r8 = B + i*n*8
        mov     r8, r10
        shl     r8, 3
        add     r8, r15

        // r9 = A + i*n*8
        mov     r9, r10
        shl     r9, 3
        add     r9, r14

        // r11 = (i+1)*n
        mov     r11, r10
        add     r11, r13

        // r10 = (i-1)*n
        sub     r10, r13

        mov     rcx, 1
.LA_col_loop:
        cmp     rcx, rbx
        jge     .LA_row_next

        // check if we can do vector of 4
        mov     rdx, rcx
        add     rdx, 3
        cmp     rdx, rbx
        jg      .LA_scalar

        // vector path - process 4 elements at once
        vmovupd ymm0, [r8 + rcx*8]        // B[i][j..j+3]
        vmovupd ymm1, [r8 + rcx*8 - 8]    // B[i][j-1..j+2]
        vmovupd ymm2, [r8 + rcx*8 + 8]    // B[i][j+1..j+4]
        
        // B[i-1][j..j+3]
        mov     rdx, rcx
        imul    rdx, 8
        add     rdx, r10
        imul    rdx, 8
        add     rdx, r15
        vmovupd ymm3, [rdx]
        
        // B[i+1][j..j+3]
        mov     rdx, rcx
        imul    rdx, 8
        add     rdx, r11
        imul    rdx, 8
        add     rdx, r15
        vmovupd ymm4, [rdx]

        vaddpd  ymm0, ymm0, ymm1
        vaddpd  ymm0, ymm0, ymm2
        vaddpd  ymm0, ymm0, ymm3
        vaddpd  ymm0, ymm0, ymm4
        vmulpd  ymm0, ymm0, [rip+.Lcoeff]

        vmovupd [r9 + rcx*8], ymm0

        add     rcx, 4
        jmp     .LA_col_loop

.LA_scalar:
        mov     rdx, rcx
.LA_scalar_loop:
        cmp     rdx, rbx
        jge     .LA_row_next

        movsd   xmm0, [r8 + rdx*8]
        addsd   xmm0, [r8 + rdx*8 - 8]
        addsd   xmm0, [r8 + rdx*8 + 8]
        mov     rax, rdx
        imul    rax, 8
        addsd   xmm0, [r15 + r10*8 + rax]
        addsd   xmm0, [r15 + r11*8 + rax]
        mulsd   xmm0, [rip+.Lcoeff_s]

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
