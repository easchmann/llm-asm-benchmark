# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
#
# for each row i: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save needed registers in callee-saved regs since we use rdi/rsi/rdx/rcx args
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # L
    movq    %rdx, %r14          # x
    movq    %rcx, %r15          # y

    xorq    %rbx, %rbx          # i = 0

.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Lrows_done

    # row pointer = L + i*n
    movq    %rbx, %r8
    imulq   %r12, %r8
    leaq    (%r13,%r8,8), %r9   # r9 = &L[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rcx, %rcx          # j = 0

    leaq    1(%rbx), %r10       # r10 = i+1 (count of elements)
    movq    %r10, %rax
    andq    $-4, %rax           # rax = floor((i+1)/4)*4

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lvec_done

    vmovupd (%r9,%rcx,8), %ymm1    # L[i][j..j+3]
    vmovupd (%r14,%rcx,8), %ymm2   # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm3   # xmm3[0] = sum of 2 lanes

.Lscalar_loop:
    cmpq    %r10, %rcx
    jge     .Lrow_done

    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    incq    %rcx
    jmp     .Lscalar_loop

.Lrow_done:
    vmovsd  %xmm3, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lrows_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret
