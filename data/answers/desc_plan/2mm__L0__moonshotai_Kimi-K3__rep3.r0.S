    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV args: rdi=ni, rsi=nj, rdx=nk, rcx=nl,
#            xmm0=alpha, xmm1=beta, r8=tmp, r9=A,
#            B/C/D on the stack.

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Entry stack slots are now 48 bytes higher:
    movq 56(%rsp), %r10        # r10 = B
    movq 64(%rsp), %r11        # r11 = C
    movq 72(%rsp), %rbx        # rbx = D
    subq $16, %rsp             # locals: [rsp]=nj&~3, [rsp+8]=nl&~3

    # Broadcast alpha -> ymm14, beta -> ymm15
    vmovddup %xmm0, %xmm14
    vinsertf128 $1, %xmm14, %ymm14, %ymm14
    vmovddup %xmm1, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15

    # Rounded element counts for the 4-wide j loops
    movq %rsi, %rax
    andq $-4, %rax
    movq %rax, (%rsp)          # nj & ~3
    movq %rcx, %rax
    andq $-4, %rax
    movq %rax, 8(%rsp)         # nl & ~3

    # ---------------- Pass 0: zero tmp (ni*nj contiguous doubles) ----
    vxorpd %ymm4, %ymm4, %ymm4
    movq %rdi, %rax
    imulq %rsi, %rax           # rax = total = ni*nj
    movq %rax, %r12
    shrq $2, %r12              # vector count
    xorl %r13d, %r13d          # byte offset
    testq %r12, %r12
    jz .Lz_tail
.Lz_loop:
    vmovupd %ymm4, (%r8,%r13)
    addq $32, %r13
    subq $1, %r12
    jnz .Lz_loop
.Lz_tail:
    testq $2, %rax
    jz .Lz_t1
    vmovupd %xmm4, (%r8,%r13)
    addq $16, %r13
.Lz_t1:
    testq $1, %rax
    jz .Lz_done
    vmovsd %xmm4, (%r8,%r13)
.Lz_done:

    # ---------------- Pass 1: tmp[i,j] += alpha*A[i,k]*B[k,j] --------
    # r12=i, r13=k, rbp=walking A ptr, r14=B row ptr, r15=tmp row ptr
    xorl %r12d, %r12d
    movq %r9, %rbp
    movq %r8, %r15
.Lp1_i:
    cmpq %rdi, %r12
    jge .Lp1_done
    movq %r10, %r14            # restart B at row 0 for this i
    xorl %r13d, %r13d
.Lp1_k:
    cmpq %rdx, %r13
    jge .Lp1_kdone
    vbroadcastsd (%rbp), %ymm3
    addq $8, %rbp              # A consumed linearly
    vmulpd %ymm14, %ymm3, %ymm3   # ymm3 = alpha * A[i,k]
    xorl %eax, %eax
.Lp1_jv:
    cmpq (%rsp), %rax          # nj & ~3
    jge .Lp1_jv_done
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rax,8)
    addq $4, %rax
    jmp .Lp1_jv
.Lp1_jv_done:
    testq $2, %rsi
    jz .Lp1_t1
    vmovupd (%r14,%rax,8), %xmm4
    vmulpd %xmm3, %xmm4, %xmm4
    vmovupd (%r15,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, (%r15,%rax,8)
    addq $2, %rax
.Lp1_t1:
    testq $1, %rsi
    jz .Lp1_k_next
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd (%r15,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r15,%rax,8)
.Lp1_k_next:
    leaq (%r14,%rsi,8), %r14   # next B row
    incq %r13
    jmp .Lp1_k
.Lp1_kdone:
    leaq (%r15,%rsi,8), %r15   # next tmp row
    incq %r12
    jmp .Lp1_i
.Lp1_done:

    # ---------------- Pass 2: D[i,j] *= beta; D[i,j] += tmp[i,k]*C[k,j]
    # r12=i, r13=k, r15=tmp row ptr, rbp=D row ptr, r14=C row ptr
    xorl %r12d, %r12d
    movq %r8, %r15
    movq %rbx, %rbp
.Lp2_i:
    cmpq %rdi, %r12
    jge .Lp2_done
    # scale D row by beta
    xorl %eax, %eax
.Lp2_sv:
    cmpq 8(%rsp), %rax         # nl & ~3
    jge .Lp2_sv_done
    vmovupd (%rbp,%rax,8), %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rax,8)
    addq $4, %rax
    jmp .Lp2_sv
.Lp2_sv_done:
    testq $2, %rcx
    jz .Lp2_st1
    vmovupd (%rbp,%rax,8), %xmm4
    vmulpd %xmm15, %xmm4, %xmm4
    vmovupd %xmm4, (%rbp,%rax,8)
    addq $2, %rax
.Lp2_st1:
    testq $1, %rcx
    jz .Lp2_scale_done
    vmovsd (%rbp,%rax,8), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp,%rax,8)
.Lp2_scale_done:
    # accumulation over k
    movq %r11, %r14            # restart C at row 0 for this i
    xorl %r13d, %r13d
.Lp2_k:
    cmpq %rsi, %r13
    jge .Lp2_kdone
    vbroadcastsd (%r15,%r13,8), %ymm3   # tmp[i,k]
    xorl %eax, %eax
.Lp2_jv:
    cmpq 8(%rsp), %rax         # nl & ~3
    jge .Lp2_jv_done
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%rbp,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rbp,%rax,8)
    addq $4, %rax
    jmp .Lp2_jv
.Lp2_jv_done:
    testq $2, %rcx
    jz .Lp2_t1
    vmovupd (%r14,%rax,8), %xmm4
    vmulpd %xmm3, %xmm4, %xmm4
    vmovupd (%rbp,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, (%rbp,%rax,8)
    addq $2, %rax
.Lp2_t1:
    testq $1, %rcx
    jz .Lp2_k_next
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd (%rbp,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rbp,%rax,8)
.Lp2_k_next:
    leaq (%r14,%rcx,8), %r14   # next C row
    incq %r13
    jmp .Lp2_k
.Lp2_kdone:
    leaq (%r15,%rsi,8), %r15   # next tmp row
    leaq (%rbp,%rcx,8), %rbp   # next D row
    incq %r12
    jmp .Lp2_i
.Lp2_done:

    # ---------------- Epilogue ---------------------------------------
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
