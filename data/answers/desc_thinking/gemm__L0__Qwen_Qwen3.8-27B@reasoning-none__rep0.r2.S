    .file   "gemm.S"
    .globl  gemm
    .type   gemm, @function
    .p2align 4

# Register plan:
# Arguments (System V ABI, x86-64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $32, %rsp

    # Save alpha and beta to stack for repeated use
    movsd   %xmm0, -8(%rbp)    # alpha
    movsd   %xmm1, -16(%rbp)   # beta

    # Save the pointer arguments to callee-saved registers
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %r9          # r9 = C (C is already in r9 per ABI, but let's be safe)
    movq    %r8, %rbx          # rbx = A
    movq    %r9, %r15          # Wait, r9 is B. Let me re-check.
    
    # Actually: 6th arg = C is in r9, 7th arg = A is in r8, 8th arg = B is on stack
    # Let me re-examine:
    # Args: ni, nj, nk, alpha, beta, C, A, B
    # ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1
    # C is the 6th argument. In System V, integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # So: 1st=rdi(ni), 2nd=rsi(nj), 3rd=rdx(nk), 4th=rcx(alpha? No, alpha is float)
    
    # For mixed int/float args in System V x86-64:
    # Integer args are assigned in order to: rdi, rsi, rdx, rcx, r8, r9
    # Float args are assigned in order to: xmm0, xmm1, xmm2, ...
    # The integer and float arg lists are separate.
    
    # So the 6 integer/pointer args are: ni, nj, nk, C, A, B
    # These go to: rdi, rsi, rdx, rcx, r8, r9
    # The 2 float args are: alpha, beta
    # These go to: xmm0, xmm1
    
    # So: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta

    movq    %rcx, %r9          # r9 = C
    movq    %r8, %rbx          # rbx = A  
    # B is in r9... wait, I just moved C to r9. Let me fix this.
    
    # Let me redo:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # We need to save C, A, B somewhere.
    
    # Let me use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = C
    # rbx = A
    # r11 = B (we'll use r11 as a temp but also store B there... hmm, r11 is caller-saved but we can save it)
    # Actually, let's just use r10 for B as well, since r10 is caller-saved.
    
    # Let me re-save properly:
    # First, get B from r9 before overwriting
    movq    %r9, %r11          # r11 = B
    movq    %r8, %rbx          # rbx = A
    movq    %rcx, %r15         # r15 = C

    # Now:
    # r12 = ni, r13 = nj, r14 = nk
    # r15 = C, rbx = A, r11 = B
    # alpha at -8(%rbp), beta at -16(%rbp)

    xorq    %r10, %r10         # i = 0 (r10 is caller-saved, we're fine to use it)

.Louter:
    cmpq    %r12, %r10
    jge     .Ldone

    # C_row = C + i * nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rdi      # rdi = &C[i*nj]

    # A_row = A + i * nk
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rsi     # rsi = &A[i*nk]

    # Multiply C row by beta
    movsd   -16(%rbp), %xmm2
    xorq    %r8, %r8                 # j = 0
.Lbeta:
    cmpq    %r13, %r8
    jge     .Lbeta_done
    movsd   (%rdi,%r8,8), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi,%r8,8)
    incq    %r8
    jmp     .Lbeta
.Lbeta_done:

    # k loop
    xorq    %rdx, %rdx               # k = 0 (use rdx for k since r14 holds nk)
.Lk:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # a = A[i*nk + k]
    movsd   (%rsi,%rdx,8), %xmm3     # xmm3 = A[i*nk+k]
    # alpha * a
    movsd   -8(%rbp), %xmm4
    mulsd   %xmm3, %xmm4             # xmm4 = alpha * A[i*nk+k]

    # B_row = B + k * nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %rax      # rax = &B[k*nj]

    # j loop
    xorq    %rcx, %rcx               # j = 0 (use rcx for j)
.Lj:
    cmpq    %r13, %rcx
    jge     .Lj_done
    # C[i*nj+j] += xmm4 * B[k*nj+j]
    movsd   (%rax,%rcx,8), %xmm5     # xmm5 = B[k*nj+j]
    mulsd   %xmm4, %xmm5
    movsd   (%rdi,%rcx,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lj
.Lj_done:

    incq    %rdx
    jmp     .Lk
.Lk_done:

    incq    %r10
    jmp     .Louter
.Ldone:
    addq    $32, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret

    .size gemm, .-gemm
