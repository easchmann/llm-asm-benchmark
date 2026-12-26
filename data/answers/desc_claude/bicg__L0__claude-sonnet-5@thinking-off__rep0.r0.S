# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [stack] = r

.globl bicg
.type bicg, @function

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r10      # m
    mov %rsi, %r11      # n
    mov %rdx, %r12      # A
    mov %rcx, %r13      # s
    mov %r8,  %r14      # q
    mov %r9,  %r15      # p
    mov 48(%rsp), %rbx  # r  (5 pushes = 40 bytes + 8 return addr = 48)

    # zero s[0..m-1]
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    cmp $4, %r10
    jl .s_tail_loop

    mov %r10, %rcx
    and $-4, %rcx        # round down to multiple of 4
.s_vec_loop:
    cmp %rcx, %rax
    jge .s_tail_loop
    movupd %xmm0, (%r13,%rax,8)
    movupd %xmm0, 16(%r13,%rax,8)
    add $4, %rax
    jmp .s_vec_loop

.s_tail_loop:
    cmp %r10, %rax
    jge .s_done
    movsd %xmm0, (%r13,%rax,8)
    inc %rax
    jmp .s_tail_loop
.s_done:

    xor %r9, %r9         # i = 0
.i_loop:
    cmp %r11, %r9
    jge .end

    # q[i] = 0.0
    xorpd %xmm1, %xmm1   # accumulator for q[i], will reduce at end
    xorpd %xmm2, %xmm2

    # compute row pointer: A + i*m*8
    mov %r9, %rax
    imul %r10, %rax
    lea (%r12,%rax,8), %rsi   # rsi = row pointer A[i*m]

    # r[i] broadcast
    movsd (%rbx,%r9,8), %xmm3
    # broadcast into ymm for vector use
    vbroadcastsd %xmm3, %ymm4   # ymm4 = r[i] broadcast (4 doubles)

    xor %rdx, %rdx       # j = 0

    mov %r10, %rcx
    and $-4, %rcx         # m rounded down to multiple of 4

    vxorpd %ymm5, %ymm5, %ymm5   # q accumulator vector

.j_vec_loop:
    cmp %rcx, %rdx
    jge .j_vec_done

    vmovupd (%rsi,%rdx,8), %ymm0      # A[i*m+j .. +3]
    # s[j] += r[i]*A[i*m+j]
    vmovupd (%r13,%rdx,8), %ymm6
    vmulpd %ymm4, %ymm0, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rdx,8)

    # q accumulate: A[i*m+j]*p[j]
    vmovupd (%r15,%rdx,8), %ymm8
    vmulpd %ymm8, %ymm0, %ymm9
    vaddpd %ymm9, %ymm5, %ymm5

    add $4, %rdx
    jmp .j_vec_loop
.j_vec_done:

    # horizontal sum of ymm5 into scalar xmm1
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, %xmm1, %xmm1

.j_tail_loop:
    cmp %r10, %rdx
    jge .j_tail_done
    movsd (%rsi,%rdx,8), %xmm0
    movsd (%rbx,%r9,8), %xmm3
    mulsd %xmm0, %xmm3
    addsd (%r13,%rdx,8), %xmm3
    movsd %xmm3, (%r13,%rdx,8)

    movsd (%rsi,%rdx,8), %xmm0
    movsd (%r15,%rdx,8), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1

    inc %rdx
    jmp .j_tail_loop
.j_tail_done:

    movsd %xmm1, (%r14,%r9,8)

    inc %r9
    jmp .i_loop

.end:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size bicg, .-bicg
