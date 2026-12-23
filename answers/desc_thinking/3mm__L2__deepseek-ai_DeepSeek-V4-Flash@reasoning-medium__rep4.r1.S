    .text
    .globl mm3

// Macro for matrix multiplication: C = A * B
// A: M x K, B: K x N, C: M x N
// Expects: A in %rdi, B in %rsi, C in %rdx
// Uses: %r8 (i), %r9 (row ptr), %r10 (j), %r11 (k)
// Clobbers: %rax, %rcx, %r8-%r11, %ymm0-%ymm2
.macro MM M, K, N
    xor %r8, %r8                // i = 0
.Lmm_i\@:
    cmpq \M, %r8
    jge .Lmm_done\@

    // r9 = C + i*N*8
    mov %r8, %rax
    imul \N, %rax
    shl $3, %rax
    lea (%rdx, %rax), %r9

    // zero row
    vxorps %ymm0, %ymm0, %ymm0
    xor %r10, %r10              // j = 0
    mov \N, %rcx
    sub $4, %rcx
    js .Lmm_zero_scalar\@
.Lmm_zero_vec\@:
    vmovupd %ymm0, (%r9, %r10, 8)
    add $4, %r10
    mov \N, %rcx
    sub %r10, %rcx              // remaining = N - j
    cmp $4, %rcx
    jge .Lmm_zero_vec\@
.Lmm_zero_scalar\@:
    cmpq \N, %r10
    jge .Lmm_zero_done\@
.Lmm_zero_scalar_loop\@:
    vmovsd %xmm0, (%r9, %r10, 8)
    inc %r10
    cmpq \N, %r10
    jl .Lmm_zero_scalar_loop\@
.Lmm_zero_done\@:

    // k loop
    xor %r11, %r11
.Lmm_k\@:
    cmpq \K, %r11
    jge .Lmm_next_i\@

    // alpha = A[i*K + k] broadcast
    mov %r8, %rax
    imul \K, %rax
    add %r11, %rax
    shl $3, %rax
    vbroadcastsd (%rdi, %rax), %ymm0

    // j loop
    xor %r10, %r10
    mov \N, %rcx
    sub $4, %rcx
    js .Lmm_scalar_j\@
.Lmm_vec_j\@:
    // B[k*N + j] vector
    mov %r11, %rax
    imul \N, %rax
    add %r10, %rax
    shl $3, %rax
    vmovupd (%rsi, %rax), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9, %r10, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %r10, 8)
    add $4, %r10
    mov \N, %rcx
    sub %r10, %rcx
    cmp $4, %rcx
    jge .Lmm_vec_j\@

.Lmm_scalar_j\@:
    cmpq \N, %r10
    jge .Lmm_k_done\@
.Lmm_scalar_j_loop\@:
    // B[k*N + j] scalar
    mov %r11, %rax
    imul \N, %rax
    add %r10, %rax
    shl $3, %rax
    vmovsd (%rsi, %rax), %xmm1
    vmovapd %xmm0, %xmm2          // copy alpha
    mulsd %xmm1, %xmm2
    vmovsd (%r9, %r10, 8), %xmm1
    addsd %xmm2, %xmm1
    vmovsd %xmm1, (%r9, %r10, 8)
    inc %r10
    cmpq \N, %r10
    jl .Lmm_scalar_j_loop\@

.Lmm_k_done\@:
    inc %r11
    jmp .Lmm_k\@

.Lmm_next_i\@:
    inc %r8
    jmp .Lmm_i\@

.Lmm_done\@:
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

    // -------- E = A * B (ni x nk * nk x nj) --------
    mov 120(%rsp), %rdi       // A
    mov 128(%rsp), %rsi       // B
    mov (%rsp), %rdx          // E
    MM %r12, %r14, %r13       // M=ni, K=nk, N=nj

    // -------- F = C * D (nj x nm * nm x nl) --------
    mov 144(%rsp), %rdi       // C
    mov 152(%rsp), %rsi       // D
    mov 136(%rsp), %rdx       // F
    MM %r13, %rbp, %r15       // M=nj, K=nm, N=nl

    // -------- G = E * F (ni x nj * nj x nl) --------
    mov (%rsp), %rdi          // E
    mov 136(%rsp), %rsi       // F
    mov 160(%rsp), %rdx       // G
    MM %r12, %r13, %r15       // M=ni, K=nj, N=nl

    vzeroupper
    // epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
