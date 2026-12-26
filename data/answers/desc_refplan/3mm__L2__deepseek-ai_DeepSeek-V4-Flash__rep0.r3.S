.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  # align to 16

    # Stack layout: orig rsp after call = 8
    # After 6 pushes + sub = 56 bytes, so original args on stack at:
    #   A: 64(%rsp), B: 72(%rsp), F: 80(%rsp),
    #   C: 88(%rsp), D: 96(%rsp), G: 104(%rsp)
    movq 64(%rsp), %rbx            # A
    movq 72(%rsp), %rbp            # B
    movq 80(%rsp), %r12            # F
    movq 88(%rsp), %r13            # C
    movq 96(%rsp), %r14            # D
    movq 104(%rsp), %r15           # G

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # All sizes remain unchanged in rdi,rsi,rdx,rcx,r8.

    # ---------- Product 1: E = A * B (ni x nk * nk x nj) ----------
    # E is in r9
    # rbx=A, rbp=B
    xor %r10d, %r10d               # i = 0
.L1_i:
    cmp %rdi, %r10
    jge .L1_done

    # row pointer: E + i*nj
    mov %rsi, %rax
    imul %r10, %rax
    lea (%r9,%rax,8), %r11         # row of E

    # zero row i of E
    mov %rsi, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
.L1_zero_vec:
    cmp %rax, %rcx
    jge .L1_zero_tail
    vmovups %ymm0, (%r11,%rcx,8)
    add $4, %rcx
    jmp .L1_zero_vec
.L1_zero_tail:
    cmp %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%r11,%rcx,8)
    inc %rcx
    jmp .L1_zero_tail
.L1_zero_done:

    # k loop over nk (rdx)
    xor %r8d, %r8d                 # k = 0
.L1_k:
    cmp %rdx, %r8
    jge .L1_next_i

    # broadcast A[i][k] = A[(i*nk + k)*8]
    mov %rdx, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm0

    # B[k][*] = B + k*nj*8
    mov %rsi, %rax
    imul %r8, %rax
    lea (%rbp,%rax,8), %r12        # row of B

    # vector part: j from 0 to q4-1
    mov %rsi, %rax
    and $-4, %rax
    xor %ecx, %ecx
.L1_vec:
    cmp %rax, %rcx
    jge .L1_scalar
    vmovups (%r11,%rcx,8), %ymm1
    vmovups (%r12,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r11,%rcx,8)
    add $4, %rcx
    jmp .L1_vec

.L1_scalar:
    cmp %rsi, %rcx
    jge .L1_k_next
    movsd (%r11,%rcx,8), %xmm1
    movsd (%r12,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r11,%rcx,8)
    inc %rcx
    jmp .L1_scalar

.L1_k_next:
    inc %r8
    jmp .L1_k

.L1_next_i:
    inc %r10
    jmp .L1_i
.L1_done:

    # ---------- Product 2: F = C * D (nj x nm * nm x nl) ----------
    # r13=C, r14=D, r12=F, rsi=nj, r8=nm, rcx=nl
    xor %r10d, %r10d               # i = 0
.L2_i:
    cmp %rsi, %r10
    jge .L2_done

    # row of F: F + i*nl
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r12,%rax,8), %r11        # row of F

    # zero row i of F
    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.L2_zero_vec:
    cmp %rax, %rbx
    jge .L2_zero_tail
    vmovups %ymm0, (%r11,%rbx,8)
    add $4, %rbx
    jmp .L2_zero_vec
.L2_zero_tail:
    cmp %rcx, %rbx
    jge .L2_zero_done
    movq $0, (%r11,%rbx,8)
    inc %rbx
    jmp .L2_zero_tail
.L2_zero_done:

    # k loop over nm (r8)
    mov %r8, %rdi                  # save nm
    xor %r11d, %r11d               # k = 0
.L2_k:
    cmp %rdi, %r11
    jge .L2_next_i

    # C[i][k] = C[(i*nm + k)*8]
    mov %rdi, %rax
    imul %r10, %rax
    add %r11, %rax
    vbroadcastsd (%r13,%rax,8), %ymm0

    # D[k][*] = D + k*nl*8
    mov %rcx, %rax
    imul %r11, %rax
    lea (%r14,%rax,8), %rbp        # row of D

    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.L2_vec:
    cmp %rax, %rbx
    jge .L2_scalar
    vmovups (%r11,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r11,%rbx,8)
    add $4, %rbx
    jmp .L2_vec

.L2_scalar:
    cmp %rcx, %rbx
    jge .L2_k_next
    movsd (%r11,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r11,%rbx,8)
    inc %rbx
    jmp .L2_scalar

.L2_k_next:
    inc %r11
    jmp .L2_k

.L2_next_i:
    inc %r10
    jmp .L2_i
.L2_done:

    # ---------- Product 3: G = E * F (ni x nj * nj x nl) ----------
    # r11=E, r12=F, r15=G, rdi=ni, rsi=nj, rcx=nl
    xor %r10d, %r10d               # i = 0
.L3_i:
    cmp %rdi, %r10
    jge .L3_done

    # row of G: G + i*nl
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r15,%rax,8), %r11        # row of G

    # zero row i of G
    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.L3_zero_vec:
    cmp %rax, %rbx
    jge .L3_zero_tail
    vmovups %ymm0, (%r11,%rbx,8)
    add $4, %rbx
    jmp .L3_zero_vec
.L3_zero_tail:
    cmp %rcx, %rbx
    jge .L3_zero_done
    movq $0, (%r11,%rbx,8)
    inc %rbx
    jmp .L3_zero_tail
.L3_zero_done:

    # k loop over nj (rsi)
    xor %r8d, %r8d                 # k = 0
.L3_k:
    cmp %rsi, %r8
    jge .L3_next_i

    # E[i][k] = E[(i*nj + k)*8]
    mov %rsi, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0

    # F[k][*] = F + k*nl*8
    mov %rcx, %rax
    imul %r8, %rax
    lea (%r12,%rax,8), %rbp        # row of F

    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.L3_vec:
    cmp %rax, %rbx
    jge .L3_scalar
    vmovups (%r11,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r11,%rbx,8)
    add $4, %rbx
    jmp .L3_vec

.L3_scalar:
    cmp %rcx, %rbx
    jge .L3_k_next
    movsd (%r11,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r11,%rbx,8)
    inc %rbx
    jmp .L3_scalar

.L3_k_next:
    inc %r8
    jmp .L3_k

.L3_next_i:
    inc %r10
    jmp .L3_i
.L3_done:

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
