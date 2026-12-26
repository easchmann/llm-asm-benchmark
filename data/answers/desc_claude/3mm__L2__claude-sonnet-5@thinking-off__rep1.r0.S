# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Computes:
#   E = A * B     (ni x nk) * (nk x nj) = ni x nj
#   F = C * D     (nj x nm) * (nm x nl) = nj x nl
#   G = E * F     (ni x nj) * (nj x nl) = ni x nl
#
# System V AMD64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   8(rsp)  = A
#   16(rsp) = B
#   24(rsp) = F
#   32(rsp) = C
#   40(rsp) = D
#   48(rsp) = G

    .text
    .globl mm3
    .type mm3,@function
mm3:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save callee-saved regs that will hold our sizes/pointers across calls
    # We will keep everything in callee-saved registers / stack slots.

    # Reserve stack space for locals (saved args)
    sub  $128, %rsp

    # Save arguments to stack slots for easy reuse
    # Incoming regs: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    mov  %rdi, -8(%rbp)    # ni
    mov  %rsi, -16(%rbp)   # nj
    mov  %rdx, -24(%rbp)   # nk
    mov  %rcx, -32(%rbp)   # nl
    mov  %r8,  -40(%rbp)   # nm
    mov  %r9,  -48(%rbp)   # E

    mov  16(%rbp), %rax    # A  (return addr at 0(rbp), saved rbp... wait)
    # NOTE: after push %rbp; mov %rsp,%rbp; push rbx,r12,r13,r14,r15 (5 pushes)
    # Stack args are located at %rbp+16 (return address at rbp+8, saved rbp at rbp+0)
    # original caller stack: [ret addr][... args on stack at ret+8 onward]
    # Actually standard: at entry, 0(%rsp)=ret addr, 8(%rsp)=arg7(A), 16(%rsp)=arg8(B), etc.
    # After push %rbp: 0(%rbp)=old rbp, 8(%rbp)=ret addr, 16(%rbp)=A, 24(%rbp)=B,
    # 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    mov  16(%rbp), %rax    # A
    mov  %rax, -56(%rbp)
    mov  24(%rbp), %rax    # B
    mov  %rax, -64(%rbp)
    mov  32(%rbp), %rax    # F
    mov  %rax, -72(%rbp)
    mov  40(%rbp), %rax    # C
    mov  %rax, -80(%rbp)
    mov  48(%rbp), %rax    # D
    mov  %rax, -88(%rbp)
    mov  56(%rbp), %rax    # G
    mov  %rax, -96(%rbp)

    #########################################################
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    #########################################################
    mov  -8(%rbp), %r10     # ni
    mov  -16(%rbp), %r11    # nj
    mov  -24(%rbp), %r12    # nk
    mov  -56(%rbp), %r13    # A
    mov  -64(%rbp), %r14    # B
    mov  -48(%rbp), %r15    # E

    xor  %rbx, %rbx         # i = 0
.L1_i_loop:
    cmp  %r10, %rbx
    jge  .L1_i_done

    xor  %rcx, %rcx         # j = 0 (outer within row, but we'll do standard ijk with zero-init)
    # zero out E row: E[i*nj + j] = 0 for j in [0,nj)
    mov  %rbx, %rax
    imul %r11, %rax         # i*nj
    lea  (%r15,%rax,8), %r9 # pointer to E row i
    mov  %r11, %rcx
    mov  %r9, %rdx
    vxorpd %ymm0, %ymm0, %ymm0
.L1_zero_loop:
    cmp  $4, %rcx
    jl   .L1_zero_tail
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L1_zero_loop
.L1_zero_tail:
    test %rcx, %rcx
    jz   .L1_zero_done
.L1_zero_tail_loop:
    vmovsd %xmm0, (%rdx)
    add  $8, %rdx
    dec  %rcx
    jnz  .L1_zero_tail_loop
.L1_zero_done:

    # for k in [0, nk): a = A[i*nk+k]; row_b = B + k*nj; E_row += a * row_b
    xor  %r8, %r8            # k = 0
.L1_k_loop:
    cmp  %r12, %r8
    jge  .L1_k_done

    # a = A[i*nk + k]
    mov  %rbx, %rax
    imul %r12, %rax
    add  %r8, %rax
    vmovsd (%r13,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # row_b pointer = B + k*nj
    mov  %r8, %rax
    imul %r11, %rax
    lea  (%r14,%rax,8), %r9   # B row k

    # E row pointer
    mov  %rbx, %rax
    imul %r11, %rax
    lea  (%r15,%rax,8), %rdx  # E row i

    mov  %r11, %rcx           # j count = nj
.L1_j_loop:
    cmp  $4, %rcx
    jl   .L1_j_tail
    vmovupd (%r9), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx)
    add  $32, %r9
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L1_j_loop
.L1_j_tail:
    test %rcx, %rcx
    jz   .L1_j_done
.L1_j_tail_loop:
    vmovsd (%r9), %xmm2
    vmovsd (%rdx), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%rdx)
    add  $8, %r9
    add  $8, %rdx
    dec  %rcx
    jnz  .L1_j_tail_loop
.L1_j_done:

    inc  %r8
    jmp  .L1_k_loop
.L1_k_done:

    inc  %rbx
    jmp  .L1_i_loop
.L1_i_done:

    #########################################################
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    #########################################################
    mov  -16(%rbp), %r10     # nj
    mov  -32(%rbp), %r11     # nl
    mov  -40(%rbp), %r12     # nm
    mov  -80(%rbp), %r13     # C
    mov  -88(%rbp), %r14     # D
    mov  -72(%rbp), %r15     # F

    xor  %rbx, %rbx          # i = 0 (row index in C/F, size nj)
.L2_i_loop:
    cmp  %r10, %rbx
    jge  .L2_i_done

    mov  %rbx, %rax
    imul %r11, %rax           # i*nl
    lea  (%r15,%rax,8), %r9   # F row i
    mov  %r11, %rcx
    mov  %r9, %rdx
    vxorpd %ymm0, %ymm0, %ymm0
.L2_zero_loop:
    cmp  $4, %rcx
    jl   .L2_zero_tail
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L2_zero_loop
.L2_zero_tail:
    test %rcx, %rcx
    jz   .L2_zero_done
.L2_zero_tail_loop:
    vmovsd %xmm0, (%rdx)
    add  $8, %rdx
    dec  %rcx
    jnz  .L2_zero_tail_loop
.L2_zero_done:

    xor  %r8, %r8             # k = 0 .. nm
.L2_k_loop:
    cmp  %r12, %r8
    jge  .L2_k_done

    mov  %rbx, %rax
    imul %r12, %rax
    add  %r8, %rax
    vmovsd (%r13,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    mov  %r8, %rax
    imul %r11, %rax
    lea  (%r14,%rax,8), %r9    # D row k

    mov  %rbx, %rax
    imul %r11, %rax
    lea  (%r15,%rax,8), %rdx   # F row i

    mov  %r11, %rcx
.L2_j_loop:
    cmp  $4, %rcx
    jl   .L2_j_tail
    vmovupd (%r9), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx)
    add  $32, %r9
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L2_j_loop
.L2_j_tail:
    test %rcx, %rcx
    jz   .L2_j_done
.L2_j_tail_loop:
    vmovsd (%r9), %xmm2
    vmovsd (%rdx), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%rdx)
    add  $8, %r9
    add  $8, %rdx
    dec  %rcx
    jnz  .L2_j_tail_loop
.L2_j_done:

    inc  %r8
    jmp  .L2_k_loop
.L2_k_done:

    inc  %rbx
    jmp  .L2_i_loop
.L2_i_done:

    #########################################################
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    #########################################################
    mov  -8(%rbp), %r10      # ni
    mov  -32(%rbp), %r11     # nl
    mov  -16(%rbp), %r12     # nj (contraction dim)
    mov  -48(%rbp), %r13     # E
    mov  -72(%rbp), %r14     # F
    mov  -96(%rbp), %r15     # G

    xor  %rbx, %rbx          # i = 0
.L3_i_loop:
    cmp  %r10, %rbx
    jge  .L3_i_done

    mov  %rbx, %rax
    imul %r11, %rax
    lea  (%r15,%rax,8), %r9   # G row i
    mov  %r11, %rcx
    mov  %r9, %rdx
    vxorpd %ymm0, %ymm0, %ymm0
.L3_zero_loop:
    cmp  $4, %rcx
    jl   .L3_zero_tail
    vmovupd %ymm0, (%rdx)
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L3_zero_loop
.L3_zero_tail:
    test %rcx, %rcx
    jz   .L3_zero_done
.L3_zero_tail_loop:
    vmovsd %xmm0, (%rdx)
    add  $8, %rdx
    dec  %rcx
    jnz  .L3_zero_tail_loop
.L3_zero_done:

    xor  %r8, %r8             # k = 0 .. nj
.L3_k_loop:
    cmp  %r12, %r8
    jge  .L3_k_done

    mov  %rbx, %rax
    imul %r12, %rax
    add  %r8, %rax
    vmovsd (%r13,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    mov  %r8, %rax
    imul %r11, %rax
    lea  (%r14,%rax,8), %r9    # F row k

    mov  %rbx, %rax
    imul %r11, %rax
    lea  (%r15,%rax,8), %rdx   # G row i

    mov  %r11, %rcx
.L3_j_loop:
    cmp  $4, %rcx
    jl   .L3_j_tail
    vmovupd (%r9), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx)
    add  $32, %r9
    add  $32, %rdx
    sub  $4, %rcx
    jmp  .L3_j_loop
.L3_j_tail:
    test %rcx, %rcx
    jz   .L3_j_done
.L3_j_tail_loop:
    vmovsd (%r9), %xmm2
    vmovsd (%rdx), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%rdx)
    add  $8, %r9
    add  $8, %rdx
    dec  %rcx
    jnz  .L3_j_tail_loop
.L3_j_done:

    inc  %r8
    jmp  .L3_k_loop
.L3_k_done:

    inc  %rbx
    jmp  .L3_i_loop
.L3_i_done:

    add  $128, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm3, .-mm3
