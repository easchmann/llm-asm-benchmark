    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # compute n*n and n-2
    movq %rsi, %r8           # r8 = n
    imulq %r8, %r8           # r8 = n*n
    leaq -2(%rsi), %r9       # r9 = n-2 (interior size)

    movq %rdx, %r10          # r10 = A
    movq %rcx, %r11          # r11 = B

    # constants
    movsd .Lc125(%rip), %xmm15
    movsd .Lcneg25(%rip), %xmm14

    movq %rdi, %r12          # r12 = tsteps

tstep_loop:
    testq %r12, %r12
    jz   done
    decq %r12

    # Forward: B from A
    movq $1, %r13            # i
i_loop_fwd:
    cmpq %r9, %r13
    jg   forward_done
    movq $1, %r14            # j
j_loop_fwd:
    cmpq %r9, %r14
    jg   next_i_fwd

    # base = (i*n + j)*n + 1
    movq %r13, %rax
    imulq %r8, %rax          # i*n*n
    movq %r14, %rbx
    imulq %rsi, %rbx         # j*n
    addq %rbx, %rax
    leaq 1(%rax), %r15       # + 1 (k=1)

    movq $1, %rcx            # k
k_loop_fwd:
    cmpq %r9, %rcx
    jg   next_j_fwd

    # index = base + k - 1  (because we added 1 above)
    movq %r15, %rax
    addq %rcx, %rax
    decq %rax                # now index = (i*n + j)*n + k

    # load center A
    movsd (%r10,%rax,8), %xmm0

    # x-direction: A[i+1] - 2*A[i] + A[i-1]
    movq %rax, %rdx
    addq %r8, %rdx
    movsd (%r10,%rdx,8), %xmm1
    mulsd %xmm14, %xmm0      # -2*A
    addsd %xmm1, %xmm0
    subq %r8, %rdx
    subq %r8, %rdx
    movsd (%r10,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0      # *0.125

    # y-direction
    movq %rax, %rdx
    addq %rsi, %rdx          # +n
    movsd (%r10,%rdx,8), %xmm1
    movq %rax, %rbx
    subq %rsi, %rbx          # -n
    movsd (%r10,%rbx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    # z-direction
    movq %rax, %rdx
    incq %rdx
    movsd (%r10,%rdx,8), %xmm1
    decq %rdx
    decq %rdx
    movsd (%r10,%rdx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    # add center A
    addsd (%r10,%rax,8), %xmm0

    # store to B
    movsd %xmm0, (%r11,%rax,8)

    incq %rcx
    jmp k_loop_fwd

next_j_fwd:
    incq %r14
    jmp j_loop_fwd

next_i_fwd:
    incq %r13
    jmp i_loop_fwd

forward_done:

    # Backward: A from B
    movq $1, %r13
i_loop_bwd:
    cmpq %r9, %r13
    jg   backward_done
    movq $1, %r14
j_loop_bwd:
    cmpq %r9, %r14
    jg   next_i_bwd

    movq %r13, %rax
    imulq %r8, %rax
    movq %r14, %rbx
    imulq %rsi, %rbx
    addq %rbx, %rax
    leaq 1(%rax), %r15

    movq $1, %rcx
k_loop_bwd:
    cmpq %r9, %rcx
    jg   next_j_bwd

    movq %r15, %rax
    addq %rcx, %rax
    decq %rax

    movsd (%r11,%rax,8), %xmm0

    # x
    movq %rax, %rdx
    addq %r8, %rdx
    movsd (%r11,%rdx,8), %xmm1
    mulsd %xmm14, %xmm0
    addsd %xmm1, %xmm0
    subq %r8, %rdx
    subq %r8, %rdx
    movsd (%r11,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0

    # y
    movq %rax, %rdx
    addq %rsi, %rdx
    movsd (%r11,%rdx,8), %xmm1
    movq %rax, %rbx
    subq %rsi, %rbx
    movsd (%r11,%rbx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r11,%rax,8), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    # z
    movq %rax, %rdx
    incq %rdx
    movsd (%r11,%rdx,8), %xmm1
    decq %rdx
    decq %rdx
    movsd (%r11,%rdx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r11,%rax,8), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    addsd (%r11,%rax,8), %xmm0

    movsd %xmm0, (%r10,%rax,8)

    incq %rcx
    jmp k_loop_bwd

next_j_bwd:
    incq %r14
    jmp j_loop_bwd

next_i_bwd:
    incq %r13
    jmp i_loop_bwd

backward_done:
    jmp tstep_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
.Lc125:   .double 0.125
.Lcneg25: .double -0.25
