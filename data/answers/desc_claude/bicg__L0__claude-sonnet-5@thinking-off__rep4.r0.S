# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   r (r.. actually passed on stack? no - 6 integer args fit in regs, 7th on stack)
#
# SysV x86-64 integer arg registers: rdi, rsi, rdx, rcx, r8, r9
# 7th arg (r) is passed on the stack at [rbp+16] (after pushing rbp) or [rsp+8] before any push.

.globl bicg
.text
.type bicg,@function
bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # stack layout after 6 pushes (48 bytes) + original return addr (8 bytes) = 56 bytes offset
    # before pushes: [rsp+8] = r (7th arg)
    # after pushes (6 pushes = 48 bytes): r is at [rsp+48+8] = [rsp+56]
    movq    56(%rsp), %r11      # r11 = r (pointer)

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8,  %rbx          # rbx = q
    movq    %r9,  %rbp          # rbp = p
    # r11 = r

    # zero out s[0..m-1]
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # rcx = i (loop index for s zeroing)
    movq    %r12, %r10          # r10 = m
    # check if m is 0 (shouldn't be per constraints, but guard anyway)
    testq   %r10, %r10
    jle     .Lzero_s_done

.Lzero_s_loop:
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Lzero_s_loop
.Lzero_s_done:

    # main loop over i in [0, n)
    xorq    %rcx, %rcx          # rcx = i
    testq   %r13, %r13
    jle     .Lmain_done

.Lmain_loop_i:
    # q[i] = 0.0
    xorpd   %xmm1, %xmm1        # xmm1 will accumulate q[i]

    # r_i = r[i]
    movsd   (%r11,%rcx,8), %xmm2   # xmm2 = r[i], broadcast for use

    # compute row base pointer: A + i*m*8  => use rax = i*m
    movq    %rcx, %rax
    imulq   %r12, %rax           # rax = i*m
    leaq    (%r14,%rax,8), %r9   # r9 = &A[i*m]  (row pointer)

    xorq    %rdx, %rdx           # rdx = j
    movq    %r12, %r10           # r10 = m

    # Check if we can vectorize: process 4 doubles at a time with AVX
    cmpq    $4, %r10
    jl      .Lscalar_j_loop

    # Broadcast r[i] into ymm3
    vbroadcastsd %xmm2, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4   # ymm4 = partial sum for q[i]

    movq    %r10, %rdi
    andq    $-4, %rdi             # rdi = m rounded down to multiple of 4

.Lvec_j_loop:
    cmpq    %rdi, %rdx
    jge     .Lvec_j_done

    vmovupd (%r9,%rdx,8), %ymm5        # A[i*m+j .. j+3]
    vmovupd (%r15,%rdx,8), %ymm6       # s[j..j+3]
    vfmadd231pd %ymm3, %ymm5, %ymm6    # actually need: s[j]+=r[i]*A  => ymm6 = ymm3*ymm5+ymm6
    vmovupd %ymm6, (%r15,%rdx,8)

    vmovupd (%rbp,%rdx,8), %ymm7       # p[j..j+3]
    vfmadd231pd %ymm5, %ymm7, %ymm4    # ymm4 += ymm5*ymm7  (A*p)

    addq    $4, %rdx
    jmp     .Lvec_j_loop

.Lvec_j_done:
    # horizontal sum of ymm4 into xmm1
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4   # xmm4 low 128 = sum of high+low
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

.Lscalar_j_loop:
    cmpq    %r10, %rdx
    jge     .Lscalar_j_done

    movsd   (%r9,%rdx,8), %xmm5        # A[i*m+j]
    movsd   (%r15,%rdx,8), %xmm6       # s[j]
    mulsd   %xmm2, %xmm5               # xmm5 = A*r[i]  -- wait need separate temp
    # recompute properly: we destroyed xmm5 (A value) by multiplying with r[i].
    # Need original A value for p multiply too. Use xmm9 as temp copy.
    # Redo this block correctly below.
    jmp     .Lscalar_fixed

.Lscalar_fixed:
    movsd   (%r9,%rdx,8), %xmm9        # xmm9 = A[i*m+j] (fresh load)
    movsd   (%r15,%rdx,8), %xmm6       # xmm6 = s[j]
    movsd   %xmm9, %xmm5               # xmm5 = copy of A value
    mulsd   %xmm2, %xmm5               # xmm5 = A*r[i]
    addsd   %xmm5, %xmm6               # xmm6 = s[j] + A*r[i]
    movsd   %xmm6, (%r15,%rdx,8)       # store s[j]

    movsd   (%rbp,%rdx,8), %xmm10      # xmm10 = p[j]
    mulsd   %xmm9, %xmm10              # xmm10 = A*p[j]
    addsd   %xmm10, %xmm1              # xmm1 += A*p[j]

    incq    %rdx
    jmp     .Lscalar_j_loop

.Lscalar_j_done:
    movsd   %xmm1, (%rbx,%rcx,8)       # q[i] = xmm1

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lmain_loop_i

.Lmain_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size bicg, .-bicg
