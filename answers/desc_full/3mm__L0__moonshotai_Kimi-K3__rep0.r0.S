# mm3: E = A*B, F = C*D, G = E*F  (row-major, double precision)
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack: 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
#
# Register plan inside loops (all phases):
#   rbx = i, r12 = j, r10 = pX (walks a row of the left matrix),
#   r13 = pY (walks down a column vector of the right matrix),
#   r11 = k counter, r14 = current row of left matrix, r15 = current row of output.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    #===========================================================
    # Phase 1: E(i,j) = sum_k A(i,k) * B(k,j)
    #   i in [0,ni=rdi), j in [0,nj=rsi), k in [0,nk=rdx)
    #   X = A (16(%rbp)), Y = B (24(%rbp)), O = E (%r9)
    #===========================================================
    xor %ebx, %ebx                  # i = 0
.L1_i:
    cmp %rdi, %rbx
    jge .L1_idone
    mov %rbx, %rax
    imul %rdx, %rax
    mov 16(%rbp), %r14
    lea (%r14,%rax,8), %r14         # r14 = &A[i*nk]
    mov %rbx, %rax
    imul %rsi, %rax
    lea (%r9,%rax,8), %r15          # r15 = &E[i*nj]
    xor %r12d, %r12d                # j = 0

.L1_jv:                             # vector loop: 4 columns of B at once
    mov %rsi, %rax
    sub %r12, %rax
    cmp $4, %rax
    jl .L1_jt
    mov %r14, %r10                  # pA = &A[i*nk]
    mov 24(%rbp), %r13
    lea (%r13,%r12,8), %r13         # pB = &B[0*nj + j]
    mov %rdx, %r11                  # k = nk
    vxorps %ymm0, %ymm0, %ymm0
.L1_kv:
    vbroadcastsd (%r10), %ymm1      # A[i*nk+k]
    vmulpd (%r13), %ymm1, %ymm1     # B[k*nj+j..j+3] * A[..]
    vaddpd %ymm1, %ymm0, %ymm0
    add $8, %r10
    lea (%r13,%rsi,8), %r13         # pB += nj
    dec %r11
    jnz .L1_kv
    vmovupd %ymm0, (%r15,%r12,8)    # E[i*nj+j..j+3]
    add $4, %r12
    jmp .L1_jv

.L1_jt:                             # scalar tail over remaining columns
    cmp %rsi, %r12
    jge .L1_jdone
    mov %r14, %r10
    mov 24(%rbp), %r13
    lea (%r13,%r12,8), %r13
    mov %rdx, %r11
    xorps %xmm0, %xmm0
.L1_kt:
    movsd (%r10), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r10
    lea (%r13,%rsi,8), %r13
    dec %r11
    jnz .L1_kt
    movsd %xmm0, (%r15,%r12,8)
    inc %r12
    jmp .L1_jt

.L1_jdone:
    inc %rbx
    jmp .L1_i
.L1_idone:

    #===========================================================
    # Phase 2: F(i,j) = sum_k C(i,k) * D(k,j)
    #   i in [0,nj=rsi), j in [0,nl=rcx), k in [0,nm=r8)
    #   X = C (40(%rbp)), Y = D (48(%rbp)), O = F (32(%rbp))
    #===========================================================
    xor %ebx, %ebx                  # i = 0
.L2_i:
    cmp %rsi, %rbx
    jge .L2_idone
    mov %rbx, %rax
    imul %r8, %rax
    mov 40(%rbp), %r14
    lea (%r14,%rax,8), %r14         # r14 = &C[i*nm]
    mov %rbx, %rax
    imul %rcx, %rax
    mov 32(%rbp), %r15
    lea (%r15,%rax,8), %r15         # r15 = &F[i*nl]
    xor %r12d, %r12d                # j = 0

.L2_jv:
    mov %rcx, %rax
    sub %r12, %rax
    cmp $4, %rax
    jl .L2_jt
    mov %r14, %r10                  # pC = &C[i*nm]
    mov 48(%rbp), %r13
    lea (%r13,%r12,8), %r13         # pD = &D[0*nl + j]
    mov %r8, %r11                   # k = nm
    vxorps %ymm0, %ymm0, %ymm0
.L2_kv:
    vbroadcastsd (%r10), %ymm1
    vmulpd (%r13), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $8, %r10
    lea (%r13,%rcx,8), %r13         # pD += nl
    dec %r11
    jnz .L2_kv
    vmovupd %ymm0, (%r15,%r12,8)
    add $4, %r12
    jmp .L2_jv

.L2_jt:
    cmp %rcx, %r12
    jge .L2_jdone
    mov %r14, %r10
    mov 48(%rbp), %r13
    lea (%r13,%r12,8), %r13
    mov %r8, %r11
    xorps %xmm0, %xmm0
.L2_kt:
    movsd (%r10), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r10
    lea (%r13,%rcx,8), %r13
    dec %r11
    jnz .L2_kt
    movsd %xmm0, (%r15,%r12,8)
    inc %r12
    jmp .L2_jt

.L2_jdone:
    inc %rbx
    jmp .L2_i
.L2_idone:

    #===========================================================
    # Phase 3: G(i,j) = sum_k E(i,k) * F(k,j)
    #   i in [0,ni=rdi), j in [0,nl=rcx), k in [0,nj=rsi)
    #   X = E (%r9), Y = F (32(%rbp)), O = G (56(%rbp))
    #===========================================================
    xor %ebx, %ebx                  # i = 0
.L3_i:
    cmp %rdi, %rbx
    jge .L3_idone
    mov %rbx, %rax
    imul %rsi, %rax
    lea (%r9,%rax,8), %r14          # r14 = &E[i*nj]
    mov %rbx, %rax
    imul %rcx, %rax
    mov 56(%rbp), %r15
    lea (%r15,%rax,8), %r15         # r15 = &G[i*nl]
    xor %r12d, %r12d                # j = 0

.L3_jv:
    mov %rcx, %rax
    sub %r12, %rax
    cmp $4, %rax
    jl .L3_jt
    mov %r14, %r10                  # pE = &E[i*nj]
    mov 32(%rbp), %r13
    lea (%r13,%r12,8), %r13         # pF = &F[0*nl + j]
    mov %rsi, %r11                  # k = nj
    vxorps %ymm0, %ymm0, %ymm0
.L3_kv:
    vbroadcastsd (%r10), %ymm1
    vmulpd (%r13), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $8, %r10
    lea (%r13,%rcx,8), %r13         # pF += nl
    dec %r11
    jnz .L3_kv
    vmovupd %ymm0, (%r15,%r12,8)
    add $4, %r12
    jmp .L3_jv

.L3_jt:
    cmp %rcx, %r12
    jge .L3_jdone
    mov %r14, %r10
    mov 32(%rbp), %r13
    lea (%r13,%r12,8), %r13
    mov %rsi, %r11
    xorps %xmm0, %xmm0
.L3_kt:
    movsd (%r10), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r10
    lea (%r13,%rcx,8), %r13
    dec %r11
    jnz .L3_kt
    movsd %xmm0, (%r15,%r12,8)
    inc %r12
    jmp .L3_jt

.L3_jdone:
    inc %rbx
    jmp .L3_i
.L3_idone:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
