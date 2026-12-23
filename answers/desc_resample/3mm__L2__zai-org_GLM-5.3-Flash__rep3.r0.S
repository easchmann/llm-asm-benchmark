# mm3.S — G = (A*B)*(C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Strategy: compute E = A*B, F = C*D with a packed "saxpy" style kernel
# (each row i of A scaled and added into row i of the result), then
# G = E*F with the same kernel.  E and F are zeroed first (they may be
# used as scratch; G is output-only so it is zeroed before accumulation).
#
# GNU as, AT&T syntax, System V AMD64.  Uses AVX/AVX2 (no AVX-512).

    .text
    .globl mm3
    .type mm3, @function

# ---------------------------------------------------------------------------
# MATMUL Cp, Cld, Ap, Bp, Bld, M, K, N
#   Cp, Bp, Ap : pointers (register or memory operand holding the address)
#   Cld, Bld   : register holding leading dimension of C / B (in doubles)
#   M, K, N    : registers holding dimensions (M x K) * (K x N)
# Assumption (satisfied by all three calls below): Bld == N, and A's row
# length is K, C's row stride is Cld == N.
# Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-5/ymm0-5, stack slot 48(%rsp)
# ---------------------------------------------------------------------------
.macro MATMUL Cp, Cld, Ap, Bp, Bld, M, K, N
    # byte stride of C rows
    mov \Cld, %rax
    shl $3, %rax
    mov %rax, 48(%rsp)

    # ---- zero C (M * Cld doubles) ----
    mov \M, %rax
    imul \Cld, %rax
    mov \Cp, %r10
    mov %rax, %rdx
    vxorpd %ymm0, %ymm0, %ymm0
.LzA\@:
    cmp $4, %rdx
    jl .LzB\@
    vmovupd %ymm0, (%r10)
    add $32, %r10
    sub $4, %rdx
    jmp .LzA\@
.LzB\@:
    test %rdx, %rdx
    je .LzC\@
    movq $0, (%r10)
    add $8, %r10
    dec %rdx
    jmp .LzB\@
.LzC\@:

    # ---- C = A * B ----
    mov \Cp, %r10              # r10: row base of C (advances by Cstr per row)
    mov \Ap, %r11              # r11: A element pointer (advances 8 bytes per k,
                               #      K*8 per row => lands on next row exactly)
    xor %edi, %edi             # i = 0
.LI\@:
    cmp %rdi, \M
    jle .LD\@
    mov \Bp, %rcx              # rcx: B row pointer (advances N*8 per k => next row)
    xor %esi, %esi             # k = 0
.LK\@:
    cmp %rsi, \K
    jle .LKR\@
    vmovsd (%r11), %xmm1       # a = A[i][k]
    vbroadcastsd %xmm1, %ymm1
    mov %r10, %rax             # rax: streaming cursor into C row
    mov \N, %rdx               # remaining elements
.LJ\@:
    cmp $8, %rdx
    jl .LJ4\@
    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    vmovupd 32(%rax), %ymm4
    vmovupd 32(%rcx), %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 32(%rax)
    add $64, %rax
    add $64, %rcx
    sub $8, %rdx
    jmp .LJ\@
.LJ4\@:
    cmp $4, %rdx
    jl .LT\@
    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    add $32, %rax
    add $32, %rcx
    sub $4, %rdx
    jmp .LJ4\@
.LT\@:
    test %rdx, %rdx
    je .LKN\@
    vmovsd (%rax), %xmm2
    vmovsd (%rcx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    add $8, %rax
    add $8, %rcx
    dec %rdx
    jmp .LT\@
.LKN\@:
    inc %rsi                   # next k
    add $8, %r11               # next A element
    jmp .LK\@
.LKR\@:
    inc %rdi                   # next row
    add 48(%rsp), %r10
    jmp .LI\@
.LD\@:
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $72, %rsp

    # Stack arguments: A, B, F, C, D, G (args 7..12).
    # Entry: rsp = R (return address at R+0), so A at R+8 ... G at R+48.
    # After 6 pushes and sub $72: offsets 128,136,144,152,160,168 from rsp.
    mov 128(%rsp), %rax
    mov %rax, 0(%rsp)          # A
    mov 136(%rsp), %rax
    mov %rax, 8(%rsp)          # B
    mov 144(%rsp), %rax
    mov %rax, 16(%rsp)         # F
    mov 152(%rsp), %rax
    mov %rax, 24(%rsp)         # C
    mov 160(%rsp), %rax
    mov %rax, 32(%rsp)         # D
    mov 168(%rsp), %rax
    mov %rax, 40(%rsp)         # G

    mov %rdi, %rbx             # ni
    mov %rsi, %rbp             # nj
    mov %rdx, %r12             # nk
    mov %rcx, %r13             # nl
    mov %r8,  %r14             # nm
    mov %r9,  %r15             # E

    # E = A * B   (E: ni x nj, ld nj; A: ni x nk; B: nk x nj)
    MATMUL %r15, %rbp, 0(%rsp), 8(%rsp), %rbp, %rbx, %r12, %rbp

    # F = C * D   (F: nj x nl, ld nl; C: nj x nm; D: nm x nl)
    MATMUL 16(%rsp), %r13, 24(%rsp), 32(%rsp), %r13, %rbp, %r14, %r13

    # G = E * F   (G: ni x nl, ld nl; E: ni x nj; F: nj x nl)
    MATMUL 40(%rsp), %r13, %r15, 16(%rsp), %r13, %rbx, %rbp, %r13

    vzeroupper
    add $72, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm3, .-mm3
