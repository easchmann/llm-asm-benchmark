        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        # Arguments:
        #   rdi = nrows
        #   rsi = ncols
        #   rdx = rowptr
        #   rcx = col
        #   r8  = val
        #   r9  = x
        #   stack (8(%rsp)) = y
        #
        # We loop over rows i = 0..nrows-1.
        #   rbx  -> current row pointer (i), initially rdi (nrows)
        #   r10  -> rowptr
        #   r11  -> col
        #   r12  -> val
        #   r13  -> x
        #   r14  -> y
        #
        # For each row:
        #   start = rowptr[i]
        #   end   = rowptr[i+1]
        #   sum   = 0.0 (four ymm accumulators)
        #
        # Inner loop processes 8 nonzeros per iteration using AVX2 FMA.
        # If the row length < 8, a scalar loop handles the row entirely.

        pushq   %rbp                    # save callee-saved registers we use
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    8(%rbp), %r14           # r14 = y

        movq    %rdx, %r10              # r10 = rowptr
        movq    %rcx, %r11              # r11 = col
        movq    %r8,  %r12              # r12 = val
        movq    %r9,  %r13              # r13 = x

        movq    $0,    %rbx             # row counter

        vzeroupper                      # transition to AVX cleanly (cheap)

        vxorpd  %xmm0, %xmm0, %xmm0     # scalar zero for accumulators

        leaq    (%r10,%rdi,8), %r8      # r8 = &rowptr[nrows] (end of rowptr)
        movq    %rdi, %rcx              # rcx = nrows (loop counter)

.Lrow:
        # start = rowptr[i]
        movq    (%r10), %rax            # start index

        # We'll need rowptr[i+1]; it's at 8(%r10) after we advance.
        leaq    8(%r10), %r10

        movq    (%r10), %rdx            # length = rowptr[i+1]
        subq    %rax, %rdx              # rdx = n = end - start
        jle     .Lempty                 # empty row -> y[i]=0

        # prepare base pointers for val and col at start index
        leaq    (%r12,%rax,8), %rbx     # rbx = &val[start]
        leaq    (%r11,%rax,8), %rsi     # rsi = &col[start]

        # set up vector accumulators (4 x 8 doubles)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # If n < 8, handle a short row with the scalar tail directly.
        cmpq    $8, %rdx
        jl      .Lscalar_tail

        # Vectorized loop over blocks of 8 nonzeros
.Lvec:
        # indices for gather
        vmovq   (%rsi),  %xmm4          # load 1 long -> low part of xmm4
        vmovq   8(%rsi), %xmm5
        vmovq   16(%rsi), %xmm6
        vmovq   24(%rsi), %xmm7

        # pack four 64-bit indices into ymm (gather needs 8 x 32/64-bit indices)
        # We want indices for x[col[j]] for j=0..3
        vinsertq $1, %xmm5, %ymm4, %ymm4    # ymm4 = [i0,i1,0,0]
        # Simpler: build via memory vector load (8 longs) -> 2 ymms of 4 longs each
        # Instead of the above messy sequence, just do two gathers of 4 doubles each.

        # Actually let's just load 4 indices at a time and gather with
        # vpcmpeqd-[style] ... simpler: use two ymm gathers for 8 doubles per
        # iteration by collecting col[j..j+3] and col[j+4..j+7].

        # Indices 0..3:
        vmovdqu (%rsi), %ymm8                 # ymm8 = 4 x 64-bit indices
        # Scale: x[col] distance = col*8, so gather using vgatherdpd with 32-bit
        # index is wrong since col can be large. Use vgatherqpd: index in ymm
        # as 4x64-bit, scale 8.
        vgatherqpd %ymm0, (%r13,%ymm8,8), %ymm16
        # Load 4 values
        vmovupd (%rbx), %ymm17
        vfmadd231pd %ymm17, %ymm16, %ymm0

        # Indices 4..7:
        vmovdqu 32(%rsi), %ymm8
        vgatherqpd %ymm0, (%r13,%ymm8,8), %ymm16
        vmovupd 32(%rbx), %ymm17
        vfmadd231pd %ymm17, %ymm16, %ymm1

        addq    $64, %rbx
        addq    $64, %rsi
        subq    $8, %rdx
        cmpq    $8, %rdx
        jge     .Lvec

        # Horizontal reduction of the 4 vector accumulators into xmm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        # Scalar tail
.Lscalar_tail:
        testq   %rdx, %rdx
        jle     .Lstore
.Lstloop:
        vmovsd  (%rbx), %xmm1           # val
        movq    (%rsi), %rax            # col[j]
        vmovsd  (%r13,%rax,8), %xmm2    # x[col]
        vfmadd231sd %xmm1, %xmm2, %xmm0
        addq    $8, %rbx
        addq    $8, %rsi
        decq    %rdx
        jg      .Lstloop

.Lstore:
        vmovsd  %xmm0, (%r14)           # y[i] = sum
        addq    $8, %r14
        decq    %rcx
        jnz     .Lrow
        jmp     .Ldone

.Lempty:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        decq    %rcx
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
