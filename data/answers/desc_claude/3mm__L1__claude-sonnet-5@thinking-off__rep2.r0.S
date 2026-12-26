# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# SysV AMD64 args:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
#
# E = A(ni x nk) * B(nk x nj)
# F = C(nj x nm) * D(nm x nl)
# G = E(ni x nj) * F(nj x nl)

.text
.globl mm3
.type mm3,@function

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9        # dummy to keep 16-byte alignment (7 pushes so far incl this = balances w/ retaddr)
    # Stack now: after 7 pushes (56 bytes) + original retaddr(8) = 64 bytes consumed
    # original arg area started at original_rsp+8; original_rsp = current_rsp+64
    # so A is at [rsp+64+8]=[rsp+72], B=[rsp+80], F=[rsp+88], C=[rsp+96], D=[rsp+104], G=[rsp+112]

    # Save sizes and E pointer (args passed in regs) before clobbering
    movq %rdi, %r10      # ni
    movq %rsi, %r11      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8,  %r14      # nm
    movq %r9,  %r15      # E   (note: r9 original value equals E, we pushed it as dummy too, fine)

    # Load pointers from stack into callee-saved regs we have left: rbx, rbp, and we reuse r10.. no,
    # we need to keep ni..E. Let's use rbx, rbp for two pointers and keep others on stack, reloading as needed.
    movq 72(%rsp), %rbx     # A
    movq 80(%rsp), %rbp     # B
    # C, D, F, G will be loaded from stack each time needed (addresses fixed, cheap to reload)

    # ---------------- Step 1: E = A * B ----------------
    # for i in [0, ni): for j in [0, nj): E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]
    xorq %rax, %rax          # i = 0
.L1_i:
    cmpq %r10, %rax
    jge .L1_end
    xorq %rcx, %rcx          # j = 0
.L1_j:
    cmpq %r11, %rcx
    jge .L1_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L1_k:
    cmpq %r12, %rdx
    jge .L1_k_end
    # addr A[i*nk+k]
    movq %rax, %r8
    imulq %r12, %r8
    addq %rdx, %r8
    vmovsd (%rbx,%r8,8), %xmm1
    # addr B[k*nj+j]
    movq %rdx, %r9
    imulq %r11, %r9
    addq %rcx, %r9
    vmovsd (%rbp,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L1_k
.L1_k_end:
    # store E[i*nj+j]
    movq %rax, %r8
    imulq %r11, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%r15,%r8,8)
    incq %rcx
    jmp .L1_j
.L1_j_end:
    incq %rax
    jmp .L1_i
.L1_end:

    # ---------------- Step 2: F = C * D ----------------
    # for i in [0,nj): for j in [0,nl): F[i*nl+j] = sum_k C[i*nm+k]*D[k*nl+j]
    movq 96(%rsp), %rbx      # C
    movq 104(%rsp), %rbp     # D
    movq 88(%rsp), %rsi      # F

    xorq %rax, %rax          # i = 0
.L2_i:
    cmpq %r11, %rax           # i < nj
    jge .L2_end
    xorq %rcx, %rcx          # j = 0
.L2_j:
    cmpq %r13, %rcx           # j < nl
    jge .L2_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L2_k:
    cmpq %r14, %rdx           # k < nm
    jge .L2_k_end
    # C[i*nm+k]
    movq %rax, %r8
    imulq %r14, %r8
    addq %rdx, %r8
    vmovsd (%rbx,%r8,8), %xmm1
    # D[k*nl+j]
    movq %rdx, %r9
    imulq %r13, %r9
    addq %rcx, %r9
    vmovsd (%rbp,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L2_k
.L2_k_end:
    movq %rax, %r8
    imulq %r13, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%rsi,%r8,8)
    incq %rcx
    jmp .L2_j
.L2_j_end:
    incq %rax
    jmp .L2_i
.L2_end:

    # ---------------- Step 3: G = E * F ----------------
    # for i in [0,ni): for j in [0,nl): G[i*nl+j] = sum_k E[i*nj+k]*F[k*nl+j]
    movq 88(%rsp), %rbp      # F
    movq 112(%rsp), %rdi     # G  (rdi free now, ni/nj etc already in r10-r14)

    xorq %rax, %rax          # i = 0
.L3_i:
    cmpq %r10, %rax           # i < ni
    jge .L3_end
    xorq %rcx, %rcx          # j = 0
.L3_j:
    cmpq %r13, %rcx           # j < nl
    jge .L3_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L3_k:
    cmpq %r11, %rdx           # k < nj
    jge .L3_k_end
    # E[i*nj+k]
    movq %rax, %r8
    imulq %r11, %r8
    addq %rdx, %r8
    vmovsd (%r15,%r8,8), %xmm1
    # F[k*nl+j]
    movq %rdx, %r9
    imulq %r13, %r9
    addq %rcx, %r9
    vmovsd (%rbp,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L3_k
.L3_k_end:
    movq %rax, %r8
    imulq %r13, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%rdi,%r8,8)
    incq %rcx
    jmp .L3_j
.L3_j_end:
    incq %rax
    jmp .L3_i
.L3_end:

    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
