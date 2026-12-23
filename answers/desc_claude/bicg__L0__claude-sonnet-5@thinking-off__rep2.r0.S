.text
.globl bicg
.type bicg,@function

# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
# Incoming regs: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack=r

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # After 6 pushes (48 bytes) + return address(8) => 7th arg at rsp+56
    movq 56(%rsp), %rbp      # r

    movq %rdi, %r10          # m
    movq %rsi, %r11          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # s
    movq %r8,  %r14          # q
    movq %r9,  %r15          # p

    # zero s[0..m-1]
    xorq %rcx, %rcx
    vxorpd %xmm0, %xmm0, %xmm0
.zero_s_loop:
    cmpq %r10, %rcx
    jge .zero_s_done
    movq %r10, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .zero_s_scalar
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .zero_s_loop
.zero_s_scalar:
    movsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .zero_s_loop
.zero_s_done:

    xorq %rbx, %rbx           # i = 0
.outer_loop:
    cmpq %r11, %rbx
    jge .done

    vxorpd %xmm1, %xmm1, %xmm1   # scalar q[i] accumulator (remainder)
    vxorpd %ymm2, %ymm2, %ymm2   # vector q[i] accumulator

    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r12,%rax,8), %r8      # row pointer A + i*m  (r8 now row ptr)

    movsd (%rbp,%rbx,8), %xmm9    # r[i] scalar, keep in xmm9 throughout
    vbroadcastsd %xmm9, %ymm3     # broadcast r[i]

    xorq %rcx, %rcx               # j = 0
.inner_vec:
    movq %r10, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .inner_scalar

    vmovupd (%r8,%rcx,8), %ymm4        # A[i*m+j..+3]
    vmovupd (%r13,%rcx,8), %ymm5       # s[j..j+3]
    vmulpd %ymm3, %ymm4, %ymm6         # r[i]*A
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)

    vmovupd (%r15,%rcx,8), %ymm7       # p[j..j+3]
    vmulpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2

    addq $4, %rcx
    jmp .inner_vec

.inner_scalar:
    cmpq %r10, %rcx
    jge .inner_done

    movsd (%r8,%rcx,8), %xmm4          # A[i*m+j]
    movsd (%r13,%rcx,8), %xmm5         # s[j]
    movsd %xmm4, %xmm10                # copy of A value
    mulsd %xmm9, %xmm4                 # r[i]*A
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13,%rcx,8)

    movsd (%r15,%rcx,8), %xmm6         # p[j]
    mulsd %xmm10, %xmm6                # A*p[j]
    addsd %xmm6, %xmm1                 # accumulate

    incq %rcx
    jmp .inner_scalar

.inner_done:
    vextractf128 $1, %ymm2, %xmm8
    vaddpd %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rbx,8)

    incq %rbx
    jmp .outer_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size bicg,.-bicg
