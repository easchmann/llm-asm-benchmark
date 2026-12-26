#include <sys/asm.h>

.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm
# R9 = E, [RSP+8] = A, [RSP+16] = B, [RSP+24] = F
# [RSP+32] = C, [RSP+40] = D, [RSP+48] = G

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # nm

    movq %r9, %r9      # E (already in r9)
    movq 8(%rbp), %r10 # A
    movq 16(%rbp), %r11 # B
    movq 24(%rbp), %rax # F
    movq 32(%rbp), %rcx # C
    movq 40(%rbp), %rdx # D
    movq 48(%rbp), %r8  # G

    # ============================================================
    # Step 1: E = A * B  (ni x nj) = (ni x nk) * (nk x nj)
    # ============================================================
    # Zero E matrix (ni * nj elements)
    movq %r12, %rdi    # ni
    imulq %r13, %rdi   # ni * nj
    testq %rdi, %rdi
    jz 1f
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r9, %rdi     # E
1:
    cmpq $4, %rdi
    jb 2f
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    subq $4, %rdi
    jmp 1b
2:
    testq %rdi, %rdi
    jz 3f
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    decq %rdi
    jmp 2b
3:
    vzeroupper

    # Compute E = A * B
    # Loop order: i (ni), k (nk), j (nj) with vectorization on j
    xorq %rax, %rax        # i = 0
loop_i_E:
    cmpq %r12, %rax
    jge end_i_E

    xorq %rbx, %rbx        # k = 0
loop_k_E:
    cmpq %r14, %rbx
    jge end_k_E

    # Load A[i*nk + k] and broadcast
    movq %rax, %rdx
    imulq %r14, %rdx       # i * nk
    addq %rbx, %rdx        # + k
    movq %r10, %rdi        # A
    vmovsd (%rdi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized inner loop over j (nj)
    xorq %rcx, %rcx        # j = 0
    movq %r11, %rdi        # B
    imulq %r13, %rbx       # k * nj
    movq %r9, %rsi         # E (base)
    imulq %r13, %rax       # i * nj
loop_j_E_vec:
    leaq (%rax,%rcx), %rdx # i*nj + j
    cmpq %r13, %rcx
    jge end_j_E_vec

    # Check if we can do 4 elements
    leaq 4(%rcx), %rdi
    cmpq %r13, %rdi
    ja end_j_E_vec

    # Load B[k*nj + j : j+4]
    vmovupd (%rdi,%rbx,8), %ymm1
    # Load E[i*nj + j : j+4]
    vmovupd (%rsi,%rdx,8), %ymm2
    # FMA: E += A_ik * B
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store back
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq $4, %rcx
    jmp loop_j_E_vec

end_j_E_vec:
    # Scalar remainder for j
    cmpq %r13, %rcx
    jge end_k_E
    movq %r11, %rdi        # B
    movq %r9, %rsi         # E
loop_j_E_scalar:
    cmpq %r13, %rcx
    jge end_k_E
    leaq (%rax,%rcx), %rdx
    vmovsd (%rdi,%rbx,8), %xmm1
    vmovsd (%rsi,%rdx,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, (%rsi,%rdx,8)
    incq %rcx
    jmp loop_j_E_scalar

end_k_E:
    incq %rbx
    jmp loop_k_E

end_i_E:
    incq %rax
    jmp loop_i_E

    vzeroupper

end_i_E_label:

    # ============================================================
    # Step 2: F = C * D  (nj x nl) = (nj x nm) * (nm x nl)
    # ============================================================
    # Zero F matrix (nj * nl elements)
    movq %r13, %rdi    # nj
    imulq %r15, %rdi   # nj * nl
    testq %rdi, %rdi
    jz 10f
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    movq 24(%rbp), %rdi # F
10:
    cmpq $4, %rdi
    jb 11f
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rdi
    jmp 10b
11:
    testq %rdi, %rdi
    jz 12f
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rdi
    jmp 11b
12:
    vzeroupper

    # Compute F = C * D
    # Loop order: i (nj), k (nm), j (nl) with vectorization on j
    xorq %rax, %rax        # i = 0
loop_i_F:
    cmpq %r13, %rax
    jge end_i_F

    xorq %rbx, %rbx        # k = 0
loop_k_F:
    cmpq %rbx, %rbx
    jge end_k_F

    # Load C[i*nm + k] and broadcast
    movq %rax, %rdx
    imulq %rbx, %rdx       # i * nm
    addq %rbx, %rdx        # + k
    movq 32(%rbp), %rdi    # C
    vmovsd (%rdi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized inner loop over j (nl)
    xorq %rcx, %rcx        # j = 0
    movq 40(%rbp), %rdi    # D
    imulq %r15, %rbx       # k * nl
    movq 24(%rbp), %rsi    # F (base)
    imulq %r15, %rax       # i * nl
loop_j_F_vec:
    leaq (%rax,%rcx), %rdx # i*nl + j
    cmpq %r15, %rcx
    jge end_j_F_vec

    leaq 4(%rcx), %rdi
    cmpq %r15, %rdi
    ja end_j_F_vec

    # Load D[k*nl + j : j+4]
    vmovupd (%rdi,%rbx,8), %ymm1
    # Load F[i*nl + j : j+4]
    vmovupd (%rsi,%rdx,8), %ymm2
    # FMA: F += C_ik * D
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store back
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq $4, %rcx
    jmp loop_j_F_vec

end_j_F_vec:
    # Scalar remainder for j
    cmpq %r15, %rcx
    jge end_k_F
    movq 40(%rbp), %rdi    # D
    movq 24(%rbp), %rsi    # F
loop_j_F_scalar:
    cmpq %r15, %rcx
    jge end_k_F
    leaq (%rax,%rcx), %rdx
    vmovsd (%rdi,%rbx,8), %xmm1
    vmovsd (%rsi,%rdx,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, (%rsi,%rdx,8)
    incq %rcx
    jmp loop_j_F_scalar

end_k_F:
    incq %rbx
    jmp loop_k_F

end_i_F:
    incq %rax
    jmp loop_i_F

    vzeroupper

end_i_F_label:

    # ============================================================
    # Step 3: G = E * F  (ni x nl) = (ni x nj) * (nj x nl)
    # ============================================================
    # Zero G matrix (ni * nl elements)
    movq %r12, %rdi    # ni
    imulq %r15, %rdi   # ni * nl
    testq %rdi, %rdi
    jz 20f
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    movq 48(%rbp), %rdi # G
20:
    cmpq $4, %rdi
    jb 21f
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rdi
    jmp 20b
21:
    testq %rdi, %rdi
    jz 22f
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rdi
    jmp 21b
22:
    vzeroupper

    # Compute G = E * F
    # Loop order: i (ni), k (nj), j (nl) with vectorization on j
    xorq %rax, %rax        # i = 0
loop_i_G:
    cmpq %r12, %rax
    jge end_i_G

    xorq %rbx, %rbx        # k = 0
loop_k_G:
    cmpq %r13, %rbx
    jge end_k_G

    # Load E[i*nj + k] and broadcast
    movq %rax, %rdx
    imulq %r13, %rdx       # i * nj
    addq %rbx, %rdx        # + k
    movq %r9, %rdi         # E
    vmovsd (%rdi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized inner loop over j (nl)
    xorq %rcx, %rcx        # j = 0
    movq 24(%rbp), %rdi    # F
    imulq %r15, %rbx       # k * nl
    movq 48(%rbp), %rsi    # G (base)
    imulq %r15, %rax       # i * nl
loop_j_G_vec:
    leaq (%rax,%rcx), %rdx # i*nl + j
    cmpq %r15, %rcx
    jge end_j_G_vec

    leaq 4(%rcx), %rdi
    cmpq %r15, %rdi
    ja end_j_G_vec

    # Load F[k*nl + j : j+4]
    vmovupd (%rdi,%rbx,8), %ymm1
    # Load G[i*nl + j : j+4]
    vmovupd (%rsi,%rdx,8), %ymm2
    # FMA: G += E_ik * F
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store back
    vmovupd %ymm2, (%rsi,%rdx,8)

    addq $4, %rcx
    jmp loop_j_G_vec

end_j_G_vec:
    # Scalar remainder for j
    cmpq %r15, %rcx
    jge end_k_G
    movq 24(%rbp), %rdi    # F
    movq 48(%rbp), %rsi    # G
loop_j_G_scalar:
    cmpq %r15, %rcx
    jge end_k_G
    leaq (%rax,%rcx), %rdx
    vmovsd (%rdi,%rbx,8), %xmm1
    vmovsd (%rsi,%rdx,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd %xmm2, (%rsi,%rdx,8)
    incq %rcx
    jmp loop_j_G_scalar

end_k_G:
    incq %rbx
    jmp loop_k_G

end_i_G:
    incq %rax
    jmp loop_i_G

    vzeroupper

end_i_G_label:

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
