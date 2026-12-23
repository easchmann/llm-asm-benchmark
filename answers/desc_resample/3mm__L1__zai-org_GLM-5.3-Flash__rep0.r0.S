# mm3.S — G = (A*B) * (C*D), computed via E = A*B, F = C*D, G = E*F
# GNU assembler, AT&T syntax, x86-64 System V Linux.

    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# Args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
#       A=8(rsp) B=16(rsp) F=24(rsp) C=32(rsp) D=40(rsp) G=48(rsp) at entry
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # --- spill arguments to stack frame ---
    # rsp = entry_rsp - 48 (pushes) - 64 (sub); stack args begin at rsp+120
    movq %r9, (%rsp)                 # E
    movq 120(%rsp), %rax
    movq %rax, 8(%rsp)               # A
    movq 128(%rsp), %rax
    movq %rax, 16(%rsp)              # B
    movq 136(%rsp), %rax
    movq %rax, 24(%rsp)              # F
    movq 144(%rsp), %rax
    movq %rax, 32(%rsp)              # C
    movq 152(%rsp), %rax
    movq %rax, 40(%rsp)              # D
    movq 160(%rsp), %rax
    movq %rax, 48(%rsp)              # G

    # --- keep sizes in callee-saved registers ---
    movq %rdi, %rbx                  # ni
    movq %rsi, %r12                  # nj
    movq %rdx, %r13                  # nk
    movq %rcx, %r14                  # nl
    movq %r8,  %r15                  # nm

    # --- E = A * B : domul(ni, nj, nk, A, B, E) ---
    movq %rbx, %rdi
    movq %r12, %rsi
    movq %r13, %rdx
    movq 8(%rsp), %rcx
    movq 16(%rsp), %r8
    movq (%rsp), %r9
    leaq .LretE(%rip), %rax
    pushq %rax
    jmp domul
.LretE:

    # --- F = C * D : domul(nj, nl, nm, C, D, F) ---
    movq %r12, %rdi
    movq %r14, %rsi
    movq %r15, %rdx
    movq 32(%rsp), %rcx
    movq 40(%rsp), %r8
    movq 24(%rsp), %r9
    leaq .LretF(%rip), %rax
    pushq %rax
    jmp domul
.LretF:

    # --- G = E * F : domul(ni, nl, nj, E, F, G) ---
    movq %rbx, %rdi
    movq %r14, %rsi
    movq %r12, %rdx
    movq (%rsp), %rcx
    movq 24(%rsp), %r8
    movq 48(%rsp), %r9
    leaq .LretG(%rip), %rax
    pushq %rax
    jmp domul
.LretG:

    # --- epilogue ---
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ---------------------------------------------------------------------------
# Internal multiply helper, invoked via a pushed return address + jmp
# (no call instruction used).
#
# domul(ni=rdi, nj=rsi, nk=rdx, A=rcx, B=r8, Out=r9)
#   Out[i][j] = sum_k A[i][k] * B[k][j]
#   A is ni x nk, B is nk x nj, Out is ni x nj, row-major.
#
# Preserves rbx and rbp; uses rax, rdi, rsi, rdx, rcx, r8, r9, r10, r11,
# xmm0-xmm2 (all caller-saved).
# ---------------------------------------------------------------------------
domul:
    pushq %rbx
    pushq %rbp

    xorl %r10d, %r10d                # i = 0
.Ldi:
    cmpq %rdi, %r10                  # i < ni ?
    jge .Ldid

    xorl %r11d, %r11d                # j = 0
.Ldj:
    cmpq %rsi, %r11                  # j < nj ?
    jge .Ldjd

    # rbp = &A[i][0] (row pointer, runs down column j of B? no: runs along row i)
    movq %rcx, %rbp
    # rbx = &B[0][j]
    movq %r8, %rbx
    leaq (%rbx,%r11,8), %rbx

    pxor  %xmm0, %xmm0               # acc = 0.0
    movq %rdx, %rax                  # k = nk

.Ldk:
    testq %rax, %rax
    je .Ldkd
    movsd (%rbp), %xmm1              # A[i][k]
    movsd (%rbx), %xmm2              # B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rbp                    # next A element:    &A[i][k+1]
    leaq (%rbx,%rsi,8), %rbx         # next B element:    &B[k+1][j] (+nj*8)
    decq %rax
    jne .Ldk

.Ldkd:
    movsd %xmm0, (%r9,%r11,8)        # Out[i][j] = acc
    incq %r11
    jmp .Ldj

.Ldjd:
    leaq (%rcx,%rdx,8), %rcx         # rowA ptr  += nk*8
    leaq (%r9,%rsi,8), %r9           # rowOut ptr += nj*8
    incq %r10
    jmp .Ldi

.Ldid:
    popq %rbp
    popq %rbx
    ret
