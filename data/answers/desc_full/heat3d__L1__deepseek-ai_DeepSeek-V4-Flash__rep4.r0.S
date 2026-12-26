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

    # compute n*n and n-2 for loop bounds
    movq %rsi, %r8           # r8 = n
    imulq %r8, %r8           # r8 = n*n
    leaq -2(%rsi), %r9       # r9 = n-2 (interior size)

    # We'll use A in r10, B in r11
    movq %rdx, %r10
    movq %rcx, %r11

    # Main time-step loop
    movq %rdi, %r12          # r12 = tsteps
tstep_loop:
    testq %r12, %r12
    jz  done
    decq %r12

    # Forward step: compute B from A
    # for i=1..n-2, j=1..n-2, k=1..n-2
    movq $1, %r13            # i
i_loop_fwd:
    cmpq %r9, %r13
    jg  forward_done
    movq $1, %r14            # j
j_loop_fwd:
    cmpq %r9, %r14
    jg  next_i_fwd

    # Compute index base for (i,j,1)
    movq %r13, %rax
    imulq %r8, %rax          # i*n*n
    movq %r14, %rbx
    imulq %rsi, %rbx         # j*n
    addq %rbx, %rax          # (i*n + j)*n
    leaq 1(%rax), %r15       # +k (k=1)
    
    # Precompute constants: 0.125, -0.25
    movsd .Lc125(%rip), %xmm15
    movsd .Lcneg25(%rip), %xmm14

    # Loop k from 1 to n-2
    movq $1, %rcx
k_loop_fwd:
    cmpq %r9, %rcx
    jg  next_j_fwd

    # index = base + k
    movq %r15, %rax
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rsi   # A[i][j][k]
    leaq (%r11,%rax,8), %rdi   # B[i][j][k]

    # Load center A value
    movsd (%rsi), %xmm0        # A[i][j][k]

    # Compute x-direction: A[i+1][j][k] - 2*A + A[i-1][j][k]
    movq %rax, %rdx
    addq %r8, %rdx             # +n*n (i+1)
    movsd (%r10,%rdx,8), %xmm1
    mulsd %xmm14, %xmm0    # -2*A
    addsd %xmm1, %xmm0
    subq %r8, %rdx
    subq %r8, %rdx            # i-1
    movsd (%r10,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0       # *0.125

    # For y-direction: need (i, j+1, k) and (i, j-1, k)
    movq %rax, %rdx
    addq %rsi, %rdx           # +n (j+1)
    movsd (%r10,%rdx,8), %xmm1
    movq %rax, %rcx_tmp
    subq %rsi, %rcx_tmp       # j-1
    movsd (%r10,%rcx_tmp,8), %xmm2
    # 0.125*( (A[j+1]+A[j-1]) - 2*A )
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    # we have A[i][j][k] in xmm0 already, need another copy
    movsd (%rsi), %xmm4
    mulsd %xmm14, %xmm4       # -2*A
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    # For z-direction: (i,j,k+1) and (i,j,k-1)
    movq %rax, %rdx
    incq %rdx
    movsd (%r10,%rdx,8), %xmm1
    decq %rdx
    decq %rdx
    movsd (%r10,%rdx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%rsi), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    # Add center A value
    addsd (%rsi), %xmm0

    # Store to B
    movsd %xmm0, (%rdi)

    incq %rcx
    jmp k_loop_fwd

next_j_fwd:
    incq %r14
    jmp j_loop_fwd

next_i_fwd:
    incq %r13
    jmp i_loop_fwd

forward_done:

    # Backward step: compute A from B
    movq $1, %r13
i_loop_bwd:
    cmpq %r9, %r13
    jg  backward_done
    movq $1, %r14
j_loop_bwd:
    cmpq %r9, %r14
    jg  next_i_bwd

    movq %r13, %rax
    imulq %r8, %rax
    movq %r14, %rbx
    imulq %rsi, %rbx
    addq %rbx, %rax
    leaq 1(%rax), %r15

    movsd .Lc125(%rip), %xmm15
    movsd .Lcneg25(%rip), %xmm14

    movq $1, %rcx
k_loop_bwd:
    cmpq %r9, %rcx
    jg  next_j_bwd

    movq %r15, %rax
    addq %rcx, %rax
    leaq (%r11,%rax,8), %rsi   # B[i][j][k]
    leaq (%r10,%rax,8), %rdi   # A[i][j][k]

    movsd (%rsi), %xmm0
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

    movq %rax, %rdx
    addq %rsi, %rdx
    movsd (%r11,%rdx,8), %xmm1
    movq %rax, %rcx_tmp
    subq %rsi, %rcx_tmp
    movsd (%r11,%rcx_tmp,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%rsi), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    movq %rax, %rdx
    incq %rdx
    movsd (%r11,%rdx,8), %xmm1
    decq %rdx
    decq %rdx
    movsd (%r11,%rdx,8), %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%rsi), %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm3, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm4, %xmm0

    addsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)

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

    .section .rodata
.Lc125: .double 0.125
.Lcneg25: .double -0.25
    .size heat3d, .-heat3d
