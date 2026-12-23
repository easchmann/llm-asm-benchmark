# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8*k] = r (7th arg, on stack)
#
# SysV: first 6 integer/pointer args in rdi,rsi,rdx,rcx,r8,r9; 7th arg (r) passed on stack
# at [rsp+8] at function entry (above return address at [rsp+0]).
#
# We push 6 registers (48 bytes) before reading the stack arg, so its offset
# becomes 8 (original) + 48 (pushes) = 56 from new rsp.

.globl bicg
.type bicg, @function

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    movq    %r8,  %rbp        # q
    movq    %r9,  %rbx        # p
    movq    56(%rsp), %r10    # r  (7th arg from stack, after 6 pushes)

    # zero s[0..m-1]
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
zero_loop_vec:
    movq    %r12, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      zero_loop_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     zero_loop_vec
zero_loop_scalar:
    cmpq    %r12, %rax
    jge     zero_done
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     zero_loop_scalar
zero_done:

    xorq    %r9, %r9          # i = 0
test_outer:
    cmpq    %r13, %r9
    jge     done

    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r8    # r8 = &A[i][0]

    vmovsd  (%r10,%r9,8), %xmm1    # r[i]
    vbroadcastsd %xmm1, %ymm2      # broadcast r[i]

    vxorpd  %ymm3, %ymm3, %ymm3    # accumulator for q[i]

    xorq    %rcx, %rcx             # j = 0
inner_vec:
    movq    %r12, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      inner_scalar_prep

    vmovupd (%r8,%rcx,8), %ymm4        # A[i][j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm5       # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    vmulpd  %ymm4, %ymm2, %ymm7        # r[i]*A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm8
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%r15,%rcx,8)

    addq    $4, %rcx
    jmp     inner_vec

inner_scalar_prep:
    vextractf128 $1, %ymm3, %xmm9
    vaddpd  %xmm9, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3        # horizontal sum -> xmm3 low

inner_scalar:
    cmpq    %r12, %rcx
    jge     inner_done

    vmovsd  (%r8,%rcx,8), %xmm4        # A[i][j]
    vmovsd  (%rbx,%rcx,8), %xmm5       # p[j]
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    vmulsd  %xmm1, %xmm4, %xmm7        # r[i]*A[i][j]
    vmovsd  (%r15,%rcx,8), %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  %xmm8, (%r15,%rcx,8)

    incq    %rcx
    jmp     inner_scalar

inner_done:
    vmovsd  %xmm3, (%rbp,%r9,8)        # q[i] = sum

    incq    %r9
    jmp     test_outer

done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size bicg, .-bicg
