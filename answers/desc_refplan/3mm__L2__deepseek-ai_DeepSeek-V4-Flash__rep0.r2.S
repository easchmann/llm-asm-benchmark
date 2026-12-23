.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  # align stack to 16

    # Save all pointer arguments in callee-saved registers
    # Stack layout after pushes: original arguments at 64,72,80,88,96,104,112(%rsp)
    movq 64(%rsp), %r11            # E
    movq 72(%rsp), %rbx            # A
    movq 80(%rsp), %rbp            # B
    movq 88(%rsp), %r12            # F
    movq 96(%rsp), %r13            # C
    movq 104(%rsp), %r14           # D
    movq 112(%rsp), %r15           # G

    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm

    # ---------- Product 1: E = A * B (ni x nk * nk x nj) ----------
    xor %r10d, %r10d               # i = 0
.P1_i:
    cmp %rdi, %r10
    jge .P1_done

    # zero row i of E
    mov %rsi, %rax
    imul %r10, %rax
    lea (%r11,%rax,8), %r9         # row of E

    # zero vector part
    mov %rsi, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
.P1_zero_vec:
    cmp %rax, %rcx
    jge .P1_zero_tail
    vmovups %ymm0, (%r9,%rcx,8)
    add $4, %rcx
    jmp .P1_zero_vec
.P1_zero_tail:
    cmp %rsi, %rcx
    jge .P1_zero_done
    movq $0, (%r9,%rcx,8)
    inc %rcx
    jmp .P1_zero_tail
.P1_zero_done:

    # k loop over nk (rdx)
    xor %r8d, %r8d                 # k=0
.P1_k:
    cmp %rdx, %r8
    jge .P1_next_i

    # broadcast A[i][k] = A[(i*nk + k)*8]
    mov %rdx, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm0

    # B[k][*] = B + k*nj*8
    mov %rsi, %rax
    imul %r8, %rax
    lea (%rbp,%rax,8), %r12        # row of B

    # vector part
    mov %rsi, %rax
    and $-4, %rax
    xor %ecx, %ecx
.P1_vec:
    cmp %rax, %rcx
    jge .P1_scalar
    vmovups (%r9,%rcx,8), %ymm1
    vmovups (%r12,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rcx,8)
    add $4, %rcx
    jmp .P1_vec

.P1_scalar:
    cmp %rsi, %rcx
    jge .P1_k_next
    movsd (%r9,%rcx,8), %xmm1
    movsd (%r12,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rcx,8)
    inc %rcx
    jmp .P1_scalar

.P1_k_next:
    inc %r8
    jmp .P1_k

.P1_next_i:
    inc %r10
    jmp .P1_i
.P1_done:

    # ---------- Product 2: F = C * D (nj x nm * nm x nl) ----------
    # r13=C, r14=D, r12=F, sizes: rsi=nj, r8=nm, rcx=nl
    xor %r10d, %r10d               # i=0
.P2_i:
    cmp %rsi, %r10
    jge .P2_done

    # zero row i of F
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r12,%rax,8), %r9         # row of F

    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.P2_zero_vec:
    cmp %rax, %rbx
    jge .P2_zero_tail
    vmovups %ymm0, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P2_zero_vec
.P2_zero_tail:
    cmp %rcx, %rbx
    jge .P2_zero_done
    movq $0, (%r9,%rbx,8)
    inc %rbx
    jmp .P2_zero_tail
.P2_zero_done:

    # k loop over nm (r8)
    mov %r8, %rdi                  # save nm in rdi (we're done with ni)
    xor %r11d, %r11d               # k=0
.P2_k:
    cmp %rdi, %r11
    jge .P2_next_i

    # C[i][k] = C[(i*nm + k)*8]
    mov %rdi, %rax
    imul %r10, %rax
    add %r11, %rax
    vbroadcastsd (%r13,%rax,8), %ymm0

    # D[k][*] = D + k*nl*8
    mov %rcx, %rax
    imul %r11, %rax
    lea (%r14,%rax,8), %rbp        # row of D

    # vector part
    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.P2_vec:
    cmp %rax, %rbx
    jge .P2_scalar
    vmovups (%r9,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P2_vec

.P2_scalar:
    cmp %rcx, %rbx
    jge .P2_k_next
    movsd (%r9,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rbx,8)
    inc %rbx
    jmp .P2_scalar

.P2_k_next:
    inc %r11
    jmp .P2_k

.P2_next_i:
    inc %r10
    jmp .P2_i
.P2_done:

    # ---------- Product 3: G = E * F (ni x nj * nj x nl) ----------
    # r11=E, r12=F, r15=G, rdi=ni, rsi=nj, rcx=nl
    xor %r10d, %r10d               # i=0
.P3_i:
    cmp %rdi, %r10
    jge .P3_done

    # zero row i of G
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r15,%rax,8), %r9         # row of G

    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.P3_zero_vec:
    cmp %rax, %rbx
    jge .P3_zero_tail
    vmovups %ymm0, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P3_zero_vec
.P3_zero_tail:
    cmp %rcx, %rbx
    jge .P3_zero_done
    movq $0, (%r9,%rbx,8)
    inc %rbx
    jmp .P3_zero_tail
.P3_zero_done:

    # k loop over nj (rsi)
    xor %r8d, %r8d                 # k=0
.P3_k:
    cmp %rsi, %r8
    jge .P3_next_i

    # E[i][k] = E[(i*nj + k)*8]
    mov %rsi, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0

    # F[k][*] = F + k*nl*8
    mov %rcx, %rax
    imul %r8, %rax
    lea (%r12,%rax,8), %rbp        # row of F

    # vector part
    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.P3_vec:
    cmp %rax, %rbx
    jge .P3_scalar
    vmovups (%r9,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P3_vec

.P3_scalar:
    cmp %rcx, %rbx
    jge .P3_k_next
    movsd (%r9,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rbx,8)
    inc %rbx
    jmp .P3_scalar

.P3_k_next:
    inc %r8
    jmp .P3_k

.P3_next_i:
    inc %r10
    jmp .P3_i
.P3_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
