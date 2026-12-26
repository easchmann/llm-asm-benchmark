.text
.globl mm3
.type mm3, @function

// Macro to zero a matrix of doubles.
// ptr: register holding the pointer to the matrix.
// count: register holding the number of doubles.
.macro zero_matrix ptr, count
    mov \ptr, %rdx
    mov \count, %rsi
    vxorpd %ymm0, %ymm0, %ymm0
    jmp .Lzero_\@_cond
.Lzero_\@_loop:
    vmovupd %ymm0, (%rdx)
    add $32, %rdx
    sub $4, %rsi
.Lzero_\@_cond:
    cmp $4, %rsi
    jge .Lzero_\@_loop
    test %rsi, %rsi
    jz .Lzero_\@_done
.Lzero_\@_tail:
    movq $0, (%rdx)
    add $8, %rdx
    dec %rsi
    jnz .Lzero_\@_tail
.Lzero_\@_done:
.endm

// Macro for C = A * B, assuming C is already zeroed.
// rows, cols, inner : registers holding the corresponding dimensions.
// matA, matB, matC  : registers pointing to A, B, C.
.macro matmul rows, cols, inner, matA, matB, matC
    mov $0, %r8                 // i = 0
.Lmatmul_\@_i:
    cmp \rows, %r8
    jge .Lmatmul_\@_i_end
    // row offsets
    mov %r8, %r9
    imul \inner, %r9            // i * inner
    mov %r8, %r10
    imul \cols, %r10            // i * cols
    // k loop
    mov $0, %r11
.Lmatmul_\@_k:
    cmp \inner, %r11
    jge .Lmatmul_\@_k_end
    // broadcast A[i,k]
    lea (%r9,%r11), %rsi
    vbroadcastsd (\matA,%rsi,8), %ymm0
    // j loop
    mov $0, %rdx
.Lmatmul_\@_j:
    // remaining = cols - j
    mov \cols, %rsi
    sub %rdx, %rsi
    cmp $4, %rsi
    jl .Lmatmul_\@_j_scalar
    // vector update: C[i, j:j+4] += A[i,k] * B[k, j:j+4]
    mov %r11, %rsi
    imul \cols, %rsi
    add %rdx, %rsi
    vmovupd (\matB,%rsi,8), %ymm1
    lea (%r10,%rdx), %rsi
    vmovupd (\matC,%rsi,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (\matC,%rsi,8)
    add $4, %rdx
    jmp .Lmatmul_\@_j
.Lmatmul_\@_j_scalar:
    cmp \cols, %rdx
    jge .Lmatmul_\@_j_done
    // scalar update
    mov %r11, %rsi
    imul \cols, %rsi
    add %rdx, %rsi
    movsd (\matB,%rsi,8), %xmm1
    lea (%r9,%r11), %rsi
    movsd (\matA,%rsi,8), %xmm0
    mulsd %xmm0, %xmm1
    lea (%r10,%rdx), %rsi
    movsd (\matC,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (\matC,%rsi,8)
    inc %rdx
    jmp .Lmatmul_\@_j_scalar
.Lmatmul_\@_j_done:
    inc %r11
    jmp .Lmatmul_\@_k
.Lmatmul_\@_k_end:
    inc %r8
    jmp .Lmatmul_\@_i
.Lmatmul_\@_i_end:
.endm

mm3:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    // Load arguments
    movq %rdi, %r12         // ni
    movq %rsi, %r13         // nj
    movq %rdx, %r14         // nk
    movq %rcx, %r15         // nl
    movq %r8, %rbx          // nm
    movq %r9, %rcx          // E

    // Load stack arguments (offsets from current rsp)
    movq 88(%rsp), %rax     // A
    movq 96(%rsp), %rbp     // B
    movq 104(%rsp), %r9     // F
    movq 112(%rsp), %r10    // C
    movq 120(%rsp), %r11    // D
    movq 128(%rsp), %rdi    // G

    // Store pointers needed later
    movq %r9, -8(%rsp)      // F
    movq %r10, -16(%rsp)    // C
    movq %r11, -24(%rsp)    // D
    movq %rdi, -32(%rsp)    // G

    // Zero E
    movq %r12, %rax
    imulq %r13, %rax        // ni*nj
    zero_matrix %rcx, %rax

    // E = A * B
    matmul %r12, %r13, %r14, %rax, %rbp, %rcx

    // Save E pointer for later (nk no longer needed)
    movq %rcx, %r14

    // Zero F
    movq -8(%rsp), %rcx     // F
    movq %r13, %rax
    imulq %r15, %rax        // nj*nl
    zero_matrix %rcx, %rax

    // F = C * D
    movq -16(%rsp), %rax    // C
    movq -24(%rsp), %rbp    // D
    movq -8(%rsp), %rcx     // F
    matmul %r13, %r15, %rbx, %rax, %rbp, %rcx

    // Zero G
    movq -32(%rsp), %rcx    // G
    movq %r12, %rax
    imulq %r15, %rax        // ni*nl
    zero_matrix %rcx, %rax

    // G = E * F
    movq %r14, %rax         // E
    movq -8(%rsp), %rcx     // F
    movq -32(%rsp), %rdx    // G
    matmul %r12, %r15, %r13, %rax, %rcx, %rdx

    // Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
