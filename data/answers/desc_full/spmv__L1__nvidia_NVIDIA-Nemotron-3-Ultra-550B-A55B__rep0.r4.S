.text
.globl spmv
.type spmv, @function
.p2align 4

spmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # nrows
    movq    %rdx, %rbp          # rowptr
    movq    %rcx, %r15          # col
    movq    %r8,  %rbx          # val
    movq    %r9,  %r14          # x
    movq    56(%rsp), %r13      # y (7th argument on stack after 6 pushes)

    # Prepare constant mask for gather (all ones)
    vxorpd  %ymm4, %ymm4, %ymm4
    vpcmpeqd %ymm4, %ymm4, %ymm4   # ymm4 = 0xFFFFFFFFFFFFFFFF in each 64-bit lane

    # Outer loop over rows
    xorl    %edi, %edi          # i = 0
.outer_loop:
    cmpq    %r12, %rdi
    jge     .done

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rbp,%rdi,8), %rax         # start = rowptr[i]
    movq    8(%rbp,%rdi,8), %r8         # end   = rowptr[i+1]
    cmpq    %rax, %r8
    je      .empty_row

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator (4 doubles)
    vxorpd  %xmm5, %xmm5, %xmm5         # scalar accumulator

    movq    %rax, %rcx                  # k = start

.vec_loop:
    leaq    4(%rcx), %rdx
    cmpq    %rdx, %r8
    jg      .scalar_loop

    # Load 4 column indices (64-bit each)
    vmovdqu (%r15,%rcx,8), %ymm1
    # Scale indices by 8 (size of double) for byte offsets
    vpsllq  $3, %ymm1, %ymm1
    # Set mask in destination register for gather
    vmovapd %ymm4, %ymm2
    # Gather 4 x values using 64-bit indices (AVX2 vgatherqpd)
    # AT&T syntax: vgatherqpd (base, index, scale), dest
    vgatherqpd (%r14,%ymm1,1), %ymm2
    # Load 4 matrix values
    vmovupd (%rbx,%rcx,8), %ymm3
    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %rdx, %rcx
    jmp     .vec_loop

.scalar_loop:
    cmpq    %rcx, %r8
    jge     .reduction

    movq    (%r15,%rcx,8), %rdx         # column index
    movsd   (%r14,%rdx,8), %xmm1        # x[col[k]]
    movsd   (%rbx,%rcx,8), %xmm2        # val[k]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    incq    %rcx
    jmp     .scalar_loop

.reduction:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm5, %xmm0                # add scalar remainder
    movsd   %xmm0, (%r13,%rdi,8)        # y[i] = sum
    jmp     .next_row

.empty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r13,%rdi,8)

.next_row:
    incq    %rdi
    jmp     .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
