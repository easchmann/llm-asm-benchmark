# x86-64 Linux, System V ABI
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

.text
.globl jacobi1d
.type jacobi1d, @function
.size jacobi1d, .Lend - jacobi1d

jacobi1d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Load constant 1.0/3.0
    movsd   .LC0(%rip), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    # Initialize registers
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %r15          # r15 = B

    # Check if n < 3
    cmpq    $3, %r13
    jle     .Ldone

    # Compute interior count: n - 2
    movq    %r13, %r14
    subq    $2, %r14            # r14 = n - 2 (original interior count)

    # Check if tsteps > 0
    testq   %r12, %r12
    jle     .Ldone

.Louter_loop:
    # Step 1: Update B from A
    # rbx = A (source), r15 = B (dest)
    movq    $1, %rsi            # start index i = 1
    movq    %r14, %rax          # save interior count
    movq    %rax, %r14          # r14 = counter for kernel

    # Vector loop for kernel 1
    cmpq    $4, %r14
    jb      .Lkernel1_scalar

.Lkernel1_vec:
    vmovupd (%rbx, %rsi, 8), %ymm1
    vmovupd -8(%rbx, %rsi, 8), %ymm0
    vmovupd 8(%rbx, %rsi, 8), %ymm2
    
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm3, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r15, %rsi, 8)
    
    addq     $4, %rsi
    subq     $4, %r14
    cmpq     $4, %r14
    jae      .Lkernel1_vec

.Lkernel1_scalar:
    testq    %r14, %r14
    jle      .Lstep2_swap

.Lkernel1_sclr:
    movsd    -8(%rbx, %rsi, 8), %xmm0
    movsd    (%rbx, %rsi, 8), %xmm1
    movsd    8(%rbx, %rsi, 8), %xmm2
    
    addsd    %xmm1, %xmm0
    addsd    %xmm2, %xmm0
    mulsd    %xmm3, %xmm0
    
    movsd    %xmm0, (%r15, %rsi, 8)
    
    incq     %rsi
    decq     %r14
    jg       .Lkernel1_sclr

.Lstep2_swap:
    # Swap rbx and r15
    movq     %rbx, %rax
    movq     %r15, %rbx
    movq     %rax, %r15

    # Step 2: Update A from B
    # rbx = B (source), r15 = A (dest)
    movq     $1, %rsi
    movq     %r14, %rax
    movq     %rax, %r14

    # Vector loop for kernel 2
    cmpq     $4, %r14
    jb       .Lkernel2_scalar

.Lkernel2_vec:
    vmovupd (%rbx, %rsi, 8), %ymm1
    vmovupd -8(%rbx, %rsi, 8), %ymm0
    vmovupd 8(%rbx, %rsi, 8), %ymm2
    
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm3, %ymm0, %ymm0
    
    vmovupd %ymm0, (%r15, %rsi, 8)
    
    addq     $4, %rsi
    subq     $4, %r14
    cmpq     $4, %r14
    jae      .Lkernel2_vec

.Lkernel2_scalar:
    testq    %r14, %r14
    jle      .Lswap_back

.Lkernel2_sclr:
    movsd    -8(%rbx, %rsi, 8), %xmm0
    movsd    (%rbx, %rsi, 8), %xmm1
    movsd    8(%rbx, %rsi, 8), %xmm2
    
    addsd    %xmm1, %xmm0
    addsd    %xmm2, %xmm0
    mulsd    %xmm3, %xmm0
    
    movsd    %xmm0, (%r15, %rsi, 8)
    
    incq     %rsi
    decq     %r14
    jg       .Lkernel2_sclr

.Lswap_back:
    # Swap back rbx and r15
    movq     %rbx, %rax
    movq     %r15, %rbx
    movq     %rax, %r15

    decq     %r12
    jg       .Louter_loop

.Ldone:
    addq     $32, %rsp
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    popq     %rbp
    ret
.Lend:

.section .rodata
.LC0:
    .double 0.333333333333333314829616256247
