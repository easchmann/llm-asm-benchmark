.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# System V x86-64 Linux:
#   Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
#   Float args:   xmm0=alpha, xmm1=beta

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp
    movdqa  %xmm12, 0(%rsp)
    movdqa  %xmm13, 8(%rsp)
    movdqa  %xmm14, 16(%rsp)
    movdqa  %xmm15, 24(%rsp)

    movq    %rdi, %r12        # r12 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r14        # r14 = nk
    movq    %rcx, %rbx        # rbx = C
    movq    %r8,  %r15        # r15 = A
    movq    %r9,  %r11        # r11 = B
    # xmm0 = alpha, xmm1 = beta

    xorq    %rax, %rax        # rax = i
.Louter:
    cmpq    %r12, %rax
    jge     .Louter_done

    # C_row = C + i*nj*8
    movq    %rax, %rdx
    mulq    %r13, %rdx
    shlq    $3, %rdx
    leaq    (%rbx, %rdx, 1), %r8   # r8 = C_row

    # A_row = A + i*nk*8
    movq    %rax, %rdx
    mulq    %r14, %rdx
    shlq    $3, %rdx
    leaq    (%r15, %rdx, 1), %r9   # r9 = A_row

    # Scale C_row by beta: for j=0..nj-1
    xorq    %rdx, %rdx       # rdx = j
.Lbeta_j:
    cmpq    %r13, %rdx
    jge     .Lbeta_done
    leaq    (%r8, %rdx, 8), %rdi   # rdi = &C_row[j]
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rdx
    jmp     .Lbeta_j
.Lbeta_done:

    # k loop: for k=0..nk-1
    xorq    %rcx, %rcx       # rcx = k
.Lk_loop:
    cmpq    %r14, %rcx
    jge     .Lk_done

    # aik = A_row[k]
    leaq    (%r9, %rcx, 8), %rdi   # rdi = &A_row[k]
    movsd   (%rdi), %xmm2          # xmm2 = aik

    # B_row = B + k*nj*8
    movq    %rcx, %rdx
    mulq    %r13, %rdx
    shlq    $3, %rdx
    leaq    (%r11, %rdx, 1), %r10  # r10 = B_row

    # j loop: for j=0..nj-1
    xorq    %rdx, %rdx       # rdx = j
.Ladd_j:
    cmpq    %r13, %rdx
    jge     .Ladd_done
    # bkj = B_row[j]
    leaq    (%r10, %rdx, 8), %rdi   # rdi = &B_row[j]
    movsd   (%rdi), %xmm3          # xmm3 = bkj
    # product = aik * bkj
    mulsd   %xmm3, %xmm2          # xmm2 = aik * bkj
    # product *= alpha
    mulsd   %xmm0, %xmm2          # xmm2 = alpha * aik * bkj
    # C_row[j] += product
    leaq    (%r8, %rdx, 8), %rdi  # rdi = &C_row[j]
    movsd   (%rdi), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi)
    incq    %rdx
    jmp     .Ladd_j
.Ladd_done:

    incq    %rcx
    jmp     .Lk_loop
.Lk_done:

    incq    %rax
    jmp     .Louter
.Louter_done:

    # Epilogue
    movdqa  0(%rsp), %xmm12
    movdqa  8(%rsp), %xmm13
    movdqa  16(%rsp), %xmm14
    movdqa  24(%rsp), %xmm15
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
