.globl spmv
.type spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments (System V ABI):
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col
    # r8  = val, r9  = x, [rbp+16] = y
    movq    16(%rbp), %r10        # y

    # Prepare all-ones mask for gather (in ymm4)
    vxorpd  %ymm4, %ymm4, %ymm4
    vcmppd  $0, %ymm4, %ymm4, %ymm4   # set all bits to 1

    xorq    %r11, %r11            # i = 0
    jmp     .Lrow_check

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %r11, 8), %r12     # start = rowptr[i]
    movq    8(%rdx, %r11, 8), %r13    # end   = rowptr[i+1]

    cmpq    %r12, %r13
    je      .Lrow_empty

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator (4 doubles)
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar accumulator

    movq    %r12, %r14                # k = start

.Lvec_loop:
    # Check if at least 4 elements remain: k+3 < end
    leaq    3(%r14), %rax
    cmpq    %r13, %rax
    jge     .Lvec_done

    # Load 4 column indices (64-bit each) from col[k] into ymm1
    vmovdqu (%rcx, %r14, 8), %ymm1

    # Copy all-ones mask to ymm2 (mask register, will be modified by gather)
    vmovapd %ymm4, %ymm2

    # Gather 4 x values: x[col[k..k+3]] into ymm3 using mask in ymm2
    vgatherqpd 0(%r9, %ymm1, 8), %ymm2, %ymm3

    # Load 4 values from val[k] into ymm2 (reuse ymm2 after gather)
    vmovupd (%r8, %r14, 8), %ymm2

    # Multiply and accumulate: ymm3 *= ymm2; ymm0 += ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %r14
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar remainder loop
.Lscalar_loop:
    cmpq    %r14, %r13
    jle     .Lscalar_done

    movq    (%rcx, %r14, 8), %rax     # col[k]
    movsd   (%r9, %rax, 8), %xmm1     # x[col[k]]
    movsd   (%r8, %r14, 8), %xmm2     # val[k]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5              # scalar accumulator

    incq    %r14
    jmp     .Lscalar_loop

.Lscalar_done:
    # Add scalar remainder to first lane of vector accumulator
    vaddsd  %xmm5, %xmm0, %xmm0

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low -> 2 doubles
    vhaddpd %xmm0, %xmm0, %xmm0       # sum the two doubles -> low 64 bits

    # Store result to y[i]
    movsd   %xmm0, (%r10, %r11, 8)

    jmp     .Lrow_next

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

.Lrow_next:
    incq    %r11

.Lrow_check:
    cmpq    %rdi, %r11
    jl      .Lrow_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
