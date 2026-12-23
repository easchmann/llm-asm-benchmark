# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * (A*B);  D = beta*D + tmp*C
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1.
# Args 7..11: tmp -> r8, A -> r9 (remaining integer registers), then on the stack:
#   B, C, D at 8(%rsp), 16(%rsp), 24(%rsp) at entry (return address at 0(%rsp)).
# After pushing 6 callee-saved registers (48 bytes), they are at:
#   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)

    .text
    .globl mm2
    .type mm2,@function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm1, %ymm3         # ymm3 = beta broadcast (kept for phase 2)
    vbroadcastsd %xmm0, %ymm0         # ymm0 = alpha broadcast (kept for phase 1)
    movq %rsi, %r10
    shlq $3, %r10                     # r10 = 8*nj (tmp/B row stride)
    movq %rdx, %r11
    shlq $3, %r11                     # r11 = 8*nk (A row stride)
    movq %rsi, %r12
    andq $-4, %r12                    # r12 = nj & -4 (vector limit, phase 1)
    movq %r8, %r13                    # r13 = tmp base -> row pointer
    movq %r9, %r14                    # r14 = A base -> row pointer
    movq 56(%rsp), %r15               # r15 = B base (walks all of B)
    xorl %ebx, %ebx                   # i = 0

# ---------------- Phase 1: tmp[i][:] = alpha * (A*B)[i][:] -----------------
.Lrow1:
    # zero the tmp row (contents are undefined scratch)
    xorl %eax, %eax
    vxorpd %ymm5, %ymm5, %ymm5
.Lzero_v:
    cmpq %r12, %rax
    jae .Lzero_s
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzero_v
.Lzero_s:
    vxorpd %xmm5, %xmm5, %xmm5
.Lzero_s2:
    cmpq %rsi, %rax
    jae .Lzero_done
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_s2
.Lzero_done:

    xorl %ebp, %ebp                   # k = 0
.Lk_loop:
    cmpq %rdx, %rbp
    jae .Lscale
    vmovsd (%r14,%rbp,8), %xmm2       # A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorl %eax, %eax                   # j = 0
.Lkv:
    cmpq %r12, %rax
    jae .Lks
    vmovupd (%r13,%rax,8), %ymm5      # tmp[i][j..j+3]
    vmovupd (%r15,%rax,8), %ymm4      # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4        # s * B
    vaddpd %ymm4, %ymm5, %ymm5        # tmp += s * B
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lkv
.Lks:
    cmpq %rsi, %rax
    jae .Lk_next
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lks
.Lk_next:
    addq %r10, %r15                   # next row of B
    incq %rbp
    jmp .Lk_loop

.Lscale:
    # tmp row *= alpha
    xorl %eax, %eax
.Lscv:
    cmpq %r12, %rax
    jae .Lscs
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lscv
.Lscs:
    cmpq %rsi, %rax
    jae .Lsc_done
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lscs
.Lsc_done:
    addq %r10, %r13                   # next row of tmp
    addq %r11, %r14                   # next row of A
    incq %rbx
    cmpq %rdi, %rbx
    jb .Lrow1

# ---------------- Phase 2: D[i][:] = beta*D[i][:] + tmp[i][:]*C ------------
    movq 72(%rsp), %r14               # r14 = D base (rows advanced below)
    movq 64(%rsp), %r15               # r15 = C row pointer (walks all of C)
    movq %rcx, %r11
    shlq $3, %r11                     # r11 = 8*nl (C/D row stride)
    movq %rcx, %r12
    andq $-4, %r12                    # r12 = nl & -4 (vector limit, phase 2)
    movq %r8, %r13                    # r13 = tmp base -> row pointer
    xorl %ebx, %ebx                   # i = 0

.Lrow2:
    # scale D row by beta
    xorl %eax, %eax
.Lbv:
    cmpq %r12, %rax
    jae .Lbs
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lbv
.Lbs:
    cmpq %rcx, %rax
    jae .Lb_done
    vmovsd (%r14,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Lbs
.Lb_done:

    xorl %ebp, %ebp                   # j = 0
.Lj_loop:
    cmpq %rsi, %rbp
    jae .Ljrow_end
    vmovsd (%r13,%rbp,8), %xmm2       # tmp[i][j]
    vbroadcastsd %xmm2, %ymm2
    xorl %eax, %eax                   # l = 0
.Llv:
    cmpq %r12, %rax
    jae .Lls
    vmovupd (%r14,%rax,8), %ymm5      # D[i][l..l+3]
    vmovupd (%r15,%rax,8), %ymm4      # C[j][l..l+3]
    vmulpd %ymm2, %ymm4, %ymm4        # tmp * C
    vaddpd %ymm4, %ymm5, %ymm5        # D += tmp * C
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Llv
.Lls:
    cmpq %rcx, %rax
    jae .Ll_next
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r14,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Lls
.Ll_next:
    addq %r11, %r15                   # next row of C
    incq %rbp
    jmp .Lj_loop
.Ljrow_end:
    addq %r11, %r14                   # next row of D
    addq %r10, %r13                   # next row of tmp
    incq %rbx
    cmpq %rdi, %rbx
    jb .Lrow2

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
