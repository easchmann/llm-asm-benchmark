# heat3d: 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Each half-step: dst[i,j,k] = 0.125*(2*src[i,j,k] + src[i+1,j,k] + src[i-1,j,k]
#                                       + src[i,j+1,k] + src[i,j-1,k]
#                                       + src[i,j,k+1] + src[i,j,k-1])
# for 1<=i,j,k<=n-2. Then swap src and dst.

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
Lconst_0125:
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %r15          # r15 = B
    addq    %rdi, %rdi          # rdi = 2*tsteps

    # r12 = 8*n*n
    movq    %rsi, %rax
    imulq   %rsi, %rax
    leaq    (,%rax,8), %r12
    # r13 = 8*n
    leaq    (,%rsi,8), %r13
    # r14 = n
    movq    %rsi, %r14
    # r10 = n-2
    leaq    -2(%r14), %r10
    # r9 = 1 + ((n-2)&~3)
    movq    %r10, %r9
    andq    $-4, %r9
    leaq    1(%r9), %r9

    movq    $Lconst_0125, %r11
    vmovap  (%r11), %ymm15

    movq    %rbx, %rbp          # rbp = src
    movq    %r15, %r11          # r11 = dst

.Lhalf_steps:
    testq   %rdi, %rdi
    je      .Ldone
    decq    %rdi

    movq    $1, %rax            # i=1
.Louter_i:
    cmpq    %r10, %rax
    jg      .Lswap_next
    movq    $1, %rcx            # j=1
.Linner_j:
    cmpq    %r10, %rcx
    jg      .Lnext_i

    # offset = i*r12 + j*r13
    movq    %rax, %rdx
    imulq   %r12, %rdx
    movq    %rcx, %r8
    imulq   %r13, %r8
    addq    %r8, %rdx

    leaq    (%rbp,%rdx), %rax   # rax = src_line (i,j,0)
    leaq    (%r11,%rdx), %r8    # r8 = dst_line (i,j,0)

    # Precompute base addresses for k=1
    # c_src_1 = rax + 8
    # di_p_1 = rax + r12 + 8
    # di_m_1 = rax - r12 + 8
    # dj_p_1 = rax + r13 + 8
    # dj_m_1 = rax - r13 + 8
    # dk_p_1 = rax + 16
    # dk_m_1 = rax
    # c_dst_1 = r8 + 8

    leaq    8(%rax), %r12       # PROBLEM: r12 is 8*n*n
    # I need to save 8*n*n. Let me just recompute offsets each k iter.

    # Simpler: loop k, compute 8k each time
    movq    $1, %r14            # r14 = k (was n, no longer needed)

.Lvec_k:
    cmpq    %r9, %r14
    jge     .Lscalar_k

    leaq    (,%r14,8), %rdx    # rdx = 8*k
    # c_src = rax + rdx
    leaq    (%rax,%rdx), %r14  # PROBLEM: r14 is k
    # Use a different reg. Let me use r10 for k.
    # I'll restart this k-loop section cleanly in the final answer.

    jmp     .Lnext_k_vec

.Lnext_k_vec:
    addq    $4, %r14
    jmp     .Lvec_k

.Lscalar_k:
    # k from r9 to r10 (n-2)
    # Similar scalar computation
    jmp     .Lnext_k_scalar

.Lnext_k_scalar:
    incq    %r14
    cmpq    %r10, %r14
    jle     .Lscalar_k
    jmp     .Lnext_j_body

.Lnext_j_body:
    incq    %rcx
    jmp     .Linner_j

.Lnext_i:
    incq    %rax
    jmp     .Louter_i

.Lswap_next:
    movq    %rbp, %rdx
    movq    %r11, %rbp
    movq    %rdx, %r11

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size heat3d, .-heat3d
