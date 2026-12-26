# mm3.S — GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
#
# Computes:
#   E = A(ni x nk) * B(nk x nj)
#   F = C(nj x nm) * D(nm x nl)
#   G = E(ni x nj) * F(nj x nl)
#
# All matrices row-major. G is output only. E and F are fully computed and
# then used as inputs for the final multiplication.
#
# Uses AVX (128-bit, VEX-encoded) instructions for the inner loops; no AVX-512.
# Each product is computed with an (i,k,j) loop ordering: for a fixed row of
# the output and a fixed k, the inner loop streams over a contiguous row of
# the second operand, accumulating 2 doubles at a time, with one scalar
# element for the odd tail. This reproduces the reference accumulation order
# element-by-element.

    .text
    .globl mm3
    .p2align 4

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack: A, B, F, C, D, G
mm3:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15                    # 6*8 = 48 bytes -> stack args move +48

    mov     %rdi, %r15              # ni
    mov     %rsi, %rbx              # nj
    mov     %rdx, %r12              # nk
    mov     %rcx, %r13              # nl
    mov     %r8,  %r14              # nm
    mov     %r9,  %rbp              # E

    # ---- E[0..][0..] = A * B : mul(ni, nj, nk, E, A, B) ----------
    mov     %r15, %rdi
    mov     %rbx, %rsi
    mov     %r12, %rdx
    mov     %rbp, %rcx              # dst = E
    mov     56(%rsp), %r8           # A
    mov     64(%rsp), %r9           # B
    call    .Lmm3_mul

    # ---- F[0..][0..] = C * D : mul(nj, nl, nm, F, C, D) ----------
    mov     %rbx, %rdi
    mov     %r13, %rsi
    mov     %r14, %rdx
    mov     72(%rsp), %rcx          # dst = F
    mov     80(%rsp), %r8           # C
    mov     88(%rsp), %r9           # D
    call    .Lmm3_mul

    # ---- G[0..][0..] = E * F : mul(ni, nl, nj, G, E, F) ----------
    mov     %r15, %rdi
    mov     %r13, %rsi
    mov     %rbx, %rdx
    mov     96(%rsp), %rcx          # dst = G
    mov     %rbp, %r8               # X = E
    mov     72(%rsp), %r9           # Y = F
    call    .Lmm3_mul

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# -----------------------------------------------------------------------------
# Local helper: generic double-precision matrix multiply
#
#   mul(long ni = %rdi,
#       long nj = %rsi,        # columns of output / stride of Y rows
#       long nk = %rdx,        # contraction dimension
#       double *dst = %rcx,    # ni x nj, contents undefined on entry
#       const double *X = %r8, # ni x nk
#       const double *Y = %r9) # nk x nj
#
# Clobbers rax, r10, r11, rdi, rsi, rdx (argument regs), xmm0-xmm2.
# Preserves rbp, rbx, r12-r15 (saved/restored here).
# -----------------------------------------------------------------------------
    .p2align 4
.Lmm3_mul:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx              # c = nj (row stride of Y / columns of dst)
    mov     %rdx, %r11              # nk (row stride of X / reduction count)
    mov     %rdi, %rbp              # i loop counter
    mov     %rcx, %r12              # current dst row pointer
    mov     %r8,  %r13              # current X row pointer
    # %r9 = Y base pointer (constant)

    .p2align 4
.Lmm3_i_loop:
    # ---- zero the current dst row (nj doubles) ----
    vpxor   %xmm2, %xmm2, %xmm2
    mov     %rbx, %rax
.Lmm3_zero:
    sub     $2, %rax
    jl      .Lmm3_zero_tail
    vmovups %xmm2, (%r12,%rax,8)    # zero elements (rax) and (rax+1)
    jmp     .Lmm3_zero
.Lmm3_zero_tail:
    test    $1, %rbx
    jz      .Lmm3_k_init
    vmovsd  %xmm2, (%r12)           # odd nj: zero element 0

    # ---- k loop over contraction dimension ----
.Lmm3_k_init:
    xor     %r15d, %r15d            # k = 0
    mov     %r9, %r14               # current Y row pointer
.Lmm3_k_loop:
    cmp     %r11, %r15
    jge     .Lmm3_k_done

    # x = X[i*nk + k], broadcast into both lanes of xmm0
    vmovddup (%r13,%r15,8), %xmm0

    # ---- vector j loop: 2 doubles per iteration ----
    mov     %rbx, %r10
    and     $-2, %r10               # n2 = nj & ~1
    xor     %eax, %eax              # j = 0 (doubling index)
.Lmm3_j_vec:
    cmp     %r10, %rax
    jae     .Lmm3_j_scalar_init
    vmovupd (%r14,%rax,8), %xmm1    # Y[k][j..j+1]
    vmulpd  %xmm0, %xmm1, %xmm1     # x * Y[k][j..j+1]
    vmovupd (%r12,%rax,8), %xmm2    # dst row current values
    vaddpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r12,%rax,8)
    add     $2, %rax
    jmp     .Lmm3_j_vec

    # ---- scalar tail (last element when nj is odd) ----
.Lmm3_j_scalar_init:
    test    $1, %rbx
    jz      .Lmm3_j_done
    vmovsd  (%r14,%rax,8), %xmm1    # Y[k][n2]
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r12,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax,8)

.Lmm3_j_done:
    add     $1, %r15                # k++
    lea     (%r14,%rbx,8), %r14     # Y row += nj
    jmp     .Lmm3_k_loop

.Lmm3_k_done:
    lea     (%r12,%rbx,8), %r12     # dst row += nj
    lea     (%r13,%r11,8), %r13     # X row += nk
    dec     %rbp
    jnz     .Lmm3_i_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
