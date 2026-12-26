    .text
    .globl mm3

// Macro for matrix multiplication: C = A * B
// A: M x K, B: K x N, C: M x N
// Expects: A in %rdi, B in %rsi, C in %rdx
// Uses: %r8 (i), %r9 (row ptr), %r10 (j), %r11 (k)
// Clobbers: %rax, %rcx, %r8-%r11, %ymm0-%ymm2
.macro MM_MULT M, K, N
    // i = 0
    mov %r8, 0
1_\@:   // i_loop
    cmpq \M, %r8
    jge 7_\@f

    // r9 = C + i*N*8
    mov %rax, %r8
    imul \N, %rax
    shl $3, %rax
    lea (%rdx, %rax), %r9

    // zero row
    vxorps %ymm0, %ymm0, %ymm0
    mov %r10, 0
    // if N < 4 -> scalar
    mov %rcx, \N
    sub $4, %rcx
    js 3_\@f
    // vector zero
2_\@:
    vmovupd %ymm0, (%r9, %r10, 8)
    add $4, %r10
    mov %rcx, \N
    sub %r10, %rcx
    cmp $4, %rcx
    jge 2_\@b
3_\@:
    // scalar zero
    cmpq \N, %r10
    jge 4_\@f
5_\@:
    vmovsd %xmm0, (%r9, %r10, 8)
    inc %r10
    cmpq \N, %r10
    jl 5_\@b
4_\@:

    // k loop
    mov %r11, 0
6_\@:   // k_loop
    cmpq \K, %r11
    jge 7_\@f

    // alpha = A[i*K + k] broadcast
    mov %rax, %r8
    imul \K, %rax
    add %r11, %rax
    shl $3, %rax
    vbroadcastsd (%rdi, %rax), %ymm0

    // j loop
    mov %r10, 0
    // vector j loop
    mov %rcx, \N
    sub $4, %rcx
    js 9_\@f
8_\@:   // vec_j_loop
    // B[k*N + j]
    mov %rax, %r11
    imul \N, %rax
    add %r10, %rax
    shl $3, %rax
    vmovupd (%rsi, %rax), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9, %r10, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %r10, 8)
    add $4, %r10
    mov %rcx, \N
    sub %r10, %rcx
    cmp $4, %rcx
    jge 8_\@b

9_\@:   // scalar j loop
    cmpq \N, %r10
    jge 11_\@f
10_\@:
    // B[k*N + j]
    mov %rax, %r11
    imul \N, %rax
    add %r10, %rax
    shl $3, %rax
    vmovsd (%rsi, %rax), %xmm1
    vmovsd %xmm0, %xmm2          // alpha
    mulsd %xmm1, %xmm2
    vmovsd (%r9, %r10, 8), %xmm1
    addsd %xmm2, %xmm1
    vmovsd %xmm1, (%r9, %r10, 8)
    inc %r10
    cmpq \N, %r10
    jl 10_\@b

11_\@:  // j done
    inc %r11
    jmp 6_\@b

7_\@:   // k done / i+1
    inc %r8
    jmp 1_\@b
.endm

mm3:
    // prologue
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    // save dimensions in callee-saved
    mov %rdi, %r12    // ni
    mov %rsi, %r13    // nj
    mov %rdx, %r14    // nk
    mov %rcx, %r15    // nl
    mov %r8, %rbp     // nm
    mov %r9, (%rsp)   // store E pointer

    // -------- E = A * B --------
    // M=ni, K=nk, N=nj
    mov (%rsp), %rdx          // E
    mov 120(%rsp), %rdi       // A
    mov 128(%rsp), %rsi       // B
    MM_MULT %r12, %r14, %r13

    // -------- F = C * D --------
    // M=nj, K=nm, N=nl
    mov 136(%rsp), %rdx       // F
    mov 144(%rsp), %rdi       // C
    mov 152(%rsp), %rsi       // D
    MM_MULT %r13, %rbp, %r15

    // -------- G = E * F --------
    // M=ni, K=nj, N=nl
    mov 160(%rsp), %rdx       // G
    mov (%rsp), %rdi          // E
    mov 136(%rsp), %rsi       // F
    MM_MULT %r12, %r13, %r15

    // epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
