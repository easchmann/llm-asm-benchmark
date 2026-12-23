.section .text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V AMD64, AT&T syntax

bicg:
    # Prologue: save registers and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load 7th argument r from stack (rbp+16)
    movq    16(%rbp), %r10          # r

    # Save arguments into callee-saved registers
    movq    %rdi, %r12               # m
    movq    %rsi, %r13               # n
    movq    %rdx, %r14               # A
    movq    %rcx, %r15               # s
    movq    %r8,  %rbp               # q
    movq    %r9,  %rbx               # p

    # Zero vector for initializing s[]
    vxorpd  %ymm0, %ymm0, %ymm0

    # ---------- Initialize s[0..m-1] = 0.0 ----------
    xorl    %eax, %eax               # j = 0
.Lzero_s:
    cmpq    %r12, %rax
    jge     .Lzero_s_done
    # Try to process 4 elements
    leaq    3(%rax), %rcx
    cmpq    %r12, %rcx
    jge     .Lzero_s_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s

.Lzero_s_scalar:
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_s

.Lzero_s_done:

    # ---------- Main loop over rows i = 0..n-1 ----------
    xorl    %r11d, %r11d             # i = 0
.Louter:
    cmpq    %r13, %r11
    jge     .Louter_done

    # q[i] = 0 (vector accumulator and scalar accumulator)
    vxorpd  %ymm1, %ymm1, %ymm1      # vq
    vxorpd  %xmm2, %xmm2, %xmm2      # scalar q_acc

    # Load r[i]
    movsd   (%r10,%r11,8), %xmm3     # r_i

    # Compute row base = A + i*m*8
    movq    %r11, %rax
    imulq   %r12, %rax               # i*m
    shlq    $3, %rax                 # *8
    leaq    (%r14,%rax), %rdi        # rdi = A + i*m*8 (row pointer)

    # Inner loop over columns j = 0..m-1
    xorl    %eax, %eax               # j = 0
.Linner:
    cmpq    %r12, %rax
    jge     .Linner_done

    # Vector path if at least 4 elements left
    leaq    3(%rax), %rcx
    cmpq    %r12, %rcx
    jge     .Linner_scalar

    # Load A[j..j+3], p[j..j+3]
    vmovupd (%rdi,%rax,8), %ymm4     # A_val
    vmovupd (%rbx,%rax,8), %ymm5     # p_val

    # q[i] += A[j] * p[j]
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    # s[j] += r_i * A[j]
    vbroadcastsd %xmm3, %ymm7        # broadcast r_i
    vmulpd  %ymm7, %ymm4, %ymm6      # r_i * A
    vmovupd (%r15,%rax,8), %ymm8     # load s[j..j+3]
    vaddpd  %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%r15,%rax,8)     # store s

    addq    $4, %rax
    jmp     .Linner

.Linner_scalar:
    # Scalar remainder for one element
    movsd   (%rdi,%rax,8), %xmm4     # A_val
    movsd   (%rbx,%rax,8), %xmm5     # p_val
    mulsd   %xmm5, %xmm4             # A*p
    addsd   %xmm4, %xmm2             # scalar q_acc

    movsd   (%rdi,%rax,8), %xmm4     # A_val (reload)
    mulsd   %xmm3, %xmm4             # r_i * A
    movsd   (%r15,%rax,8), %xmm6     # s_val
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r15,%rax,8)

    incq    %rax
    jmp     .Linner

.Linner_done:
    # Reduce vector accumulator and add to scalar q_acc
    vextractf128 $1, %ymm1, %xmm4    # high 128 bits
    vaddpd  %xmm1, %xmm4, %xmm4      # [a+c, b+d]
    vhaddpd %xmm4, %xmm4, %xmm4      # [ (a+c)+(b+d), ... ]
    addsd   %xmm4, %xmm2             # q[i] = total sum

    movsd   %xmm2, (%rbp,%r11,8)     # store q[i]

    incq    %r11
    jmp     .Louter

.Louter_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
