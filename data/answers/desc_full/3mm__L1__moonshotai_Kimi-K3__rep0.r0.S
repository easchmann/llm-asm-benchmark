# mm3.S — E = A*B, F = C*D, G = E*F  (row-major doubles)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#                  stack args: A=16(%rbp) B=24(%rbp) F=32(%rbp)
#                              C=40(%rbp) D=48(%rbp) G=56(%rbp)

    .text

# Generic GEMM: OUT(i,j) = sum_k LHS(i,k)*RHS(k,j)
#   nrow rows, ncol columns, nk inner dimension.
#   LHS row stride = nk, RHS row stride = ncol, OUT row stride = ncol.
# Uses rax, rbx, r10, r11, r12, r14, r15, ymm0-ymm3.
# Arg registers (rdi,rsi,rdx,rcx,r8,r9) and rbp are NOT clobbered.
.macro GEMM nrow, ncol, nk, outp, lhsp, rhsp
    xor %ebx, %ebx                  # i = 0
0:  cmp \nrow, %rbx
    jge 9f                          # i >= nrow -> done

    mov %rbx, %rax
    imul \ncol, %rax
    lea 0(,%rax,8), %r14
    add \outp, %r14                 # r14 = &OUT[i][0]

    mov %rbx, %rax
    imul \nk, %rax
    lea 0(,%rax,8), %r15
    add \lhsp, %r15                 # r15 = &LHS[i][0]

    # zero OUT row i
    xor %r10d, %r10d                # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
1:  mov %r10, %rax
    add $4, %rax
    cmp \ncol, %rax
    jg 2f                           # j+4 > ncol -> scalar tail
    vmovupd %ymm0, (%r14,%r10,8)
    mov %rax, %r10
    jmp 1b
2:  cmp \ncol, %r10
    jge 3f
    vmovsd %xmm0, (%r14,%r10,8)
    inc %r10
    jmp 2b

    # for k: OUT[i][:] += LHS[i][k] * RHS[k][:]
3:  xor %r12d, %r12d                # k = 0
4:  cmp \nk, %r12
    jge 8f

    mov %r12, %rax
    imul \ncol, %rax
    lea 0(,%rax,8), %r11
    add \rhsp, %r11                 # r11 = &RHS[k][0]

    vbroadcastsd (%r15,%r12,8), %ymm1   # a = LHS[i][k]

    xor %r10d, %r10d                # j = 0
5:  mov %r10, %rax
    add $4, %rax
    cmp \ncol, %rax
    jg 6f
    vmovupd (%r14,%r10,8), %ymm2
    vmulpd (%r11,%r10,8), %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10,8)
    mov %rax, %r10
    jmp 5b
6:  cmp \ncol, %r10
    jge 7f
    vmovsd (%r14,%r10,8), %xmm2
    vmovsd (%r11,%r10,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%r10,8)
    inc %r10
    jmp 6b

7:  inc %r12
    jmp 4b

8:  inc %rbx
    jmp 0b
9:
.endm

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

    # E(i,j) = sum_k A(i,k)*B(k,j):  ni x nj, inner nk
    GEMM %rdi, %rsi, %rdx, %r9,      16(%rbp), 24(%rbp)

    # F(i,j) = sum_k C(i,k)*D(k,j):  nj x nl, inner nm
    GEMM %rsi, %rcx, %r8,  32(%rbp), 40(%rbp), 48(%rbp)

    # G(i,j) = sum_k E(i,k)*F(k,j):  ni x nl, inner nj
    GEMM %rdi, %rcx, %rsi, 56(%rbp), %r9,      32(%rbp)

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
