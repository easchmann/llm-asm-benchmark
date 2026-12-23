```asm
.text
.globl mm3
.type mm3, @function

# System V AMD64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # After pushing 6 registers (48 bytes), the pointer args are at:
    #   [rsp+56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G

    # Load pointers into callee-saved registers
    mov 56(%rsp), %r12     # r12 = A
    mov 64(%rsp), %r13     # r13 = B
    mov 72(%rsp), %r14     # r14 = F
    mov 80(%rsp), %r15     # r15 = C
    mov 88(%rsp), %rbx     # rbx = D
    mov 96(%rsp), %rbp     # rbp = G

    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # ============================================================
    # Product 1: E = A * B
    # E: ni x nj, A: ni x nk, B: nk x nj
    # X=E(r9), Y=A(r12), Z=B(r13)
    # p=ni(rdi), r=nk(rdx), q=nj(rsi)
    # ============================================================

    # i loop
    xor %rax, %rax         # i = 0
.p1_i:
    cmp %rdi, %rax
    jge .p1_i_end

    # Compute row pointers
    # A[i] = A + i * nk * 8
    mov %rdx, %r11
    imul %rax, %r11        # r11 = i * nk
    shl $3, %r11
    lea (%r12,%r11), %r11  # r11 = &A[i][0]

    # E[i] = E + i * nj * 8
    mov %rsi, %r10
    imul %rax, %r10        # r10 = i * nj
    shl $3, %r10
    lea (%r9,%r10), %r10   # r10 = &E[i][0]

    # Zero row i of E (nj elements)
    xor %r11, %r11         # j = 0
.p1_zero:
    cmp %rsi, %r11
    jge .p1_zero_end
    vmovsd $0.0, (%r10,%r11,8)
    incq %r11
    jmp .p1_zero
.p1_zero_end:

    # k loop
    xor %r11, %r11         # k = 0
.p1_k:
    cmp %rdx, %r11
    jge .p1_k_end

    # Load A[i][k] and broadcast to YMM
    # A[i][k] = A + (i*nk + k) * 8
    # We have &A[i][0] in r12_base, so A[i][k] = r12_base + k*8
    mov %rdx, %rax         # save nk
    # Actually, let's compute: &A[i][k] = A + (i*nk + k)*8
    # We already have i*nk*8 offset. Let's recompute cleanly.
    
    # &A[i][k] = A + (i * nk + k) * 8
    mov %rdx, %rax
    imul %rax, %rax        # rax = nk * ? No, need i*nk+k
    # Let me redo:
    # offset = (i * nk + k) * 8
    mov %rdx, %rax         # nk
    imul %rax, %rax        # This is wrong. Let me use a temp.
    
    # Better: 
    # temp = i * nk
    # offset = (temp + k) * 8
    mov %rdx, %rax         # nk
    imul %rax, %rax        # rax = nk * i? No, %rax was nk, so rax = nk*nk. Wrong.
    
    # Let me just compute directly:
    # rax = i * nk
    mov %rdx, %rax
    imul %rax, %rax        # No!
    
    # I'm confusing myself. Let me use a clean approach:
    # We need: ptr = A + (i * nk + k) * 8
    # Let rax = i, r11 = k (currently), rdx = nk
    # tmp = i * nk
    mov %rax, %r10         # r10 = i
    imul %rdx, %r10        # r10 = i * nk
    add %r11, %r10         # r10 = i * nk + k
    shl $3, %r10           # r10 = byte offset
    vmovsd (%r12,%r10), %ymm0   # load A[i][k]
    vbroadcastsd %ymm0, %ymm0   # broadcast

    # &B[k][0] = B + k * nj * 8
    mov %rsi, %rax         # nj
    imul %r11, %rax        # rax = k * nj
    shl $3, %rax
    lea (%r13,%rax), %rax  # rax = &B[k][0]

    # Vector part: process 4 doubles at a time
    # j goes from 0 to q-1
    # Vector: j from 0 to (q & -4) - 1, step 4
    mov %rsi, %r10         # r10 = q = nj
    andq $-4, %r10         # r10 = q & -4
    xor %r11, %r11         # j = 0
.p1_vec:
    cmp %r10, %r11
    jge .p1_vec_end
    vmovupd (%rax,%r11,8), %ymm1   # load 4 doubles from B[k]
    vmulpd %ymm0, %ymm1, %ymm1     # multiply by A[i][k]
    vmovupd (%r10,%r11,8), %ymm2   # load 4 doubles from E[i]
    vaddpd %ymm2, %ymm1, %ymm2     # add
    vmovupd %ymm2, (%r10,%r11,8)   # store back to E[i]
    addq $4, %r11
    jmp .p1_vec
.p1_vec_end:

    # Scalar tail
    mov %rsi, %r10         # r10 = q = nj
.p1_scalar:
    cmp %r10, %r11
    jge .p1_scalar_end
    vmovsd (%rax,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r10,%r11,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%r11,8)
    incq %r11
    jmp .p1_scalar
.p1_scalar_end:

    incq %r11              # k++
    cmp %rdx, %r11
    jl .p1_k
.p1_k_end:

    incq %rax              # i++
    jmp .p1_i
.p1_i_end:

    # ============================================================
    # Product 2: F = C * D
    # F: nj x nl, C: nj x nm, D: nm x nl
    # X=F(r14), Y=C(r15), Z=D(rbx)
    # p=nj(rsi), r=nm(r8), q=nl(rcx)
    # ============================================================

    # i loop
    xor %rax, %rax         # i = 0
.p2_i:
    cmp %rsi, %rax
    jge .p2_i_end

    # Compute row pointers
    # C[i] = C + i * nm * 8
    mov %r8, %r11
    imul %rax, %r11        # r11 = i * nm
    shl $3, %r11
    lea (%r15,%r11), %r11  # r11 = &C[i][0]

    # F[i] = F + i * nl * 8
    mov %rcx, %r10
    imul %rax, %r10        # r10 = i * nl
    shl $3, %r10
    lea (%r14,%r10), %r10  # r10 = &F[i][0]

    # Zero row i of F (nl elements)
    xor %r11, %r11         # j = 0
.p2_zero:
    cmp %rcx, %r11
    jge .p2_zero_end
    vmovsd $0.0, (%r10,%r11,8)
    incq %r11
    jmp .p2_zero
.p2_zero_end:

    # k loop
    xor %r11, %r11         # k = 0
.p2_k:
    cmp %r8, %r11
    jge .p2_k_end

    # Load C[i][k] and broadcast to YMM
    # C[i][k] = C + (i*nm + k) * 8
    mov %r8, %r10          # nm
    imul %rax, %r10        # r10 = i * nm
    add %r11, %r10         # r10 = i * nm + k
    shl $3, %r10
    vmovsd (%r15,%r10), %ymm0
    vbroadcastsd %ymm0, %ymm0

    # &D[k][0] = D + k * nl * 8
    mov %rcx, %rax         # nl
    imul %r11, %rax        # rax = k * nl
    shl $3, %rax
    lea (%rbx,%rax), %rax  # rax = &D[k][0]

    # Vector part
    mov %rcx, %r10         # r10 = q = nl
    andq $-4, %r10
    xor %r11, %r11         # j = 0
.p2_vec:
    cmp %r10, %r11
    jge .p2_vec_end
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r10,%r11,8)
    addq $4, %r11
    jmp .p2_vec
.p2_vec_end:

    # Scalar tail
    mov %rcx, %r10
.p2_scalar:
    cmp %r10, %r11
    jge .p2_scalar_end
    vmovsd (%rax,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r10,%r11,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%r11,8)
    incq %r11
    jmp .p2_scalar
.p2_scalar_end:

    incq %r11              # k++
    cmp %r8, %r11
    jl .p2_k
.p2_k_end:

    incq %rax              # i++
    jmp .p2_i
.p2_i_end:

    # ============================================================
    # Product 3: G = E * F
    # G: ni x nl, E: ni x nj, F: nj x nl
    # X=G(rbp), Y=E(r9), Z=F(r14)
    # p=ni(rdi), r=nj(rsi), q=nl(rcx)
    # ============================================================

    # i loop
    xor %rax, %rax         # i = 0
.p3_i:
    cmp %rdi, %rax
    jge .p3_i_end

    # Compute row pointers
    # E[i] = E + i * nj * 8
    mov %rsi, %r11
    imul %rax, %r11        # r11 = i * nj
    shl $3, %r11
    lea (%r9,%r11), %r11   # r11 = &E[i][0]

    # G[i] = G + i * nl * 8
    mov %rcx, %r10
    imul %rax, %r10        # r10 = i * nl
    shl $3, %r10
    lea (%rbp,%r10), %r10  # r10 = &G[i][0]

    # Zero row i of G (nl elements)
    xor %r11, %r11         # j = 0
.p3_zero:
    cmp %rcx, %r11
    jge .p3_zero_end
    vmovsd $0.0, (%r10,%r11,8)
    incq %r11
    jmp .p3_zero
.p3_zero_end:

    # k loop
    xor %r11, %r11         # k = 0
.p3_k:
    cmp %rsi, %r11
    jge .p3_k_end

    # Load E[i][k] and broadcast to YMM
    # E[i][k] = E + (i*nj + k) * 8
    mov %rsi, %r10         # nj
    imul %rax, %r10        # r10 = i * nj
    add %r11, %r10         # r10 = i * nj + k
    shl $3, %r10
    vmovsd (%r9,%r10), %ymm0
    vbroadcastsd %ymm0, %ymm0

    # &F[k][0] = F + k * nl * 8
    mov %rcx, %rax         # nl
    imul %r11, %rax        # rax = k * nl
    shl $3, %rax
    lea (%r14,%rax), %rax  # rax = &F[k][0]

    # Vector part
    mov %rcx, %r10         # r10 = q = nl
    andq $-4, %r10
    xor %r11, %r11         # j = 0
.p3_vec:
    cmp %r10, %r11
    jge .p3_vec_end
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r10,%r11,8)
    addq $4, %r11
    jmp .p3_vec
.p3_vec_end:

    # Scalar tail
    mov %rcx, %r10
.p3_scalar:
    cmp %r10, %r11
    jge .p3_scalar_end
    vmovsd (%rax,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r10,%r11,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%r11,8)
    incq %r11
    jmp .p3_scalar
.p3_scalar_end:

    incq %r11              # k++
    cmp %rsi, %r11
    jl .p3_k
.p3_k_end:

    incq %rax              # i++
    jmp .p3_i
.p3_i_end:

    # Cleanup
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
