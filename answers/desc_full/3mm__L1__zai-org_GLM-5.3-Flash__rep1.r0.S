# mm3.S
# G = E * F, where E = A * B and F = C * D
# GNU assembler, AT&T syntax, x86-64 System V, Linux
# Uses SSE2/AVX/AVX2 (no AVX-512), no external calls.

    .text
    .globl mm3
    .type  mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Register args (SysV): ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
# Stack args:           A, B, F, C, D, G  (in order)

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $56, %rsp                    # 48 (pushes) + 56 -> rsp % 16 == 0

    mov  %rdi, 0(%rsp)                # save ni
    mov  %rsi, 8(%rsp)                # save nj
    mov  %rdx, 16(%rsp)               # save nk
    mov  %rcx, 24(%rsp)               # save nl
    mov  %r8,  32(%rsp)               # save nm
    mov  %r9,  40(%rsp)               # save E
    # stack args relative to current rsp: A @ 112, B @ 120, F @ 128,
    #                                    C @ 136, D @ 144, G @ 152

    # ---------------- E = A(ni x nk) * B(nk x nj) ----------------
    # gemm(m=ni, n=nj, K=nk, A, B, C=E);  rdi/rsi/rdx already correct
    mov  112(%rsp), %rcx              # A
    mov  120(%rsp), %r8               # B
    # r9 = E already
    call mm3_gemm

    # ---------------- F = C(nj x nm) * D(nm x nl) ----------------
    mov  8(%rsp),  %rdi               # m = nj
    mov  24(%rsp), %rsi               # n = nl
    mov  32(%rsp), %rdx               # K = nm
    mov  136(%rsp), %rcx              # C
    mov  144(%rsp), %r8               # D
    mov  128(%rsp), %r9               # F
    call mm3_gemm

    # ---------------- G = E(ni x nj) * F(nj x nl) ----------------
    mov  0(%rsp),  %rdi               # m = ni
    mov  24(%rsp), %rsi               # n = nl
    mov  8(%rsp),  %rdx               # K = nj
    mov  40(%rsp), %rcx               # E
    mov  128(%rsp), %r8               # F
    mov  152(%rsp), %r9               # G
    call mm3_gemm

    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm3, .-mm3

# ---------------------------------------------------------------------------
# Internal generic GEMM kernel:
#   mm3_gemm(long m, long n, long K,
#            const double *A /* m x K */,
#            const double *B /* K x n */,
#            double *C       /* m x n */)
# Computes C[i][j] = sum_k A[i][k]*B[k][j] (row-major).
#
# Register args: m=rdi, n=rsi, K=rdx, A=rcx, B=r8, C=r9
# Callee-saved regs only (rbp, rbx, r12-r15): safe to call from mm3.
#
# Register map inside kernel:
#   rbp = remaining rows (m)
#   rbx = B base pointer (fixed)
#   r10 = K*8   (A row stride)
#   r11 = n*8   (B row stride / C row stride)
#   r12 = current row of C
#   r13 = current row of A
#   r14 = n
#   r15 = K
#   rdi = byte length of the vectorized (multiple-of-4) part of the row
#   rax = byte offset j within the row (loop variable)
# ---------------------------------------------------------------------------
mm3_gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbp                   # m
    mov  %rsi, %r14                   # n
    mov  %rdx, %r15                   # K
    mov  %rsi, %r11
    shl  $3, %r11                     # r11 = n*8
    mov  %rdx, %r10
    shl  $3, %r10                     # r10 = K*8
    mov  %r8,  %rbx                   # B base
    mov  %rcx, %r13                   # A row 0
    mov  %r9,  %r12                   # C row 0
    mov  %rsi, %rdi
    and  $-4, %rdi
    shl  $3, %rdi                     # rdi = (n & ~3) * 8 : byte limit of AVX part

row_loop:
    # ---- zero the current C row (C row = accumulator) ----
    mov  %r12, %rsi
    mov  %r14, %rax                   # count = n
    vpxor %xmm0, %xmm0, %xmm0
z_loop:
    cmp  $4, %rax
    jl   z_tail
    vmovups %ymm0, (%rsi)
    sub  $4, %rax
    add  $32, %rsi
    jmp  z_loop
z_tail:
    cmp  $2, %rax
    jl   z_one
    vmovups %xmm0, (%rsi)
    add  $16, %rsi
    sub  $2, %rax
z_one:
    test %rax, %rax
    jz   z_done
    vmovsd %xmm0, (%rsi)
z_done:

    # ---- vectorized part: j chunks of 4 columns, full dot products in ymm4
    xor  %eax, %eax                   # j byte offset
v_loop:
    cmp  %rdi, %rax
    jae  t_loop
    lea  (%rbx,%rax), %r9             # B row slice base: &B[k][j]
    vxorps %ymm4, %ymm4, %ymm4        # accumulator
    mov  %r13, %rcx                   # A row pointer
    mov  %r15, %rdx                   # k counter
kv_loop:
    vmovddup (%rcx), %ymm1            # broadcast A[i][k]
    vmovupd  (%r9),  %ymm2            # B[k][j..j+3]
    vmulpd   %ymm1,  %ymm2, %ymm3
    vaddpd   %ymm3,  %ymm4, %ymm4
    add  $8, %rcx                     # next A element
    add  %r11, %r9                    # next B row (stride n*8)
    dec  %rdx
    jnz  kv_loop
    vmovupd %ymm4, (%r12,%rax)        # store E/F/G row chunk (accumulated over all k)
    add  $32, %rax
    jmp  v_loop

    # ---- scalar tail: remaining 0..3 columns of the row
t_loop:
    cmp  %r11, %rax                   # j*8 < n*8 ?
    jae  row_end
    lea  (%rbx,%rax), %r9
    vxorps %xmm6, %xmm6, %xmm6        # accumulator
    mov  %r13, %rcx
    mov  %r15, %rdx
kt_loop:
    vmovsd  (%rcx), %xmm5             # A[i][k]
    vmulsd  (%r9),  %xmm5, %xmm5      # * B[k][j]
    vaddsd  %xmm5,  %xmm6, %xmm6
    add  $8, %rcx
    add  %r11, %r9
    dec  %rdx
    jnz  kt_loop
    vmovsd  %xmm6, (%r12,%rax)
    add  $8, %rax
    jmp  t_loop

row_end:
    add  %r11, %r12                   # next C row
    add  %r10, %r13                   # next A row
    dec  %rbp
    jnz  row_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm3_gemm, .-mm3_gemm

    .section .note.GNU-stack,"",@progbits
