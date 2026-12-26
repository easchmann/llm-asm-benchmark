    .text
    .globl spmv
spmv:
    # Save callee-saved register
    push %rbx

    # Load y pointer from stack (at offset 16 after push)
    mov 16(%rsp), %r10

    # Outer loop over rows
.Louter:
    test %rdi, %rdi              # remaining rows == 0?
    jz  .Ldone

    # Load start and end indices for current row
    mov (%rdx), %rsi             # start = rowptr[i]
    mov 8(%rdx), %rax            # end   = rowptr[i+1]

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    xorpd  %xmm5, %xmm5, %xmm5   # scalar accumulator for tail

    # Check for empty row
    cmp %rsi, %rax
    je  .Lempty_row

    # Set up loop counter k = start
    mov %rsi, %r11

.Lvector_loop:
    # Check if k + 4 > end  (i.e., fewer than 4 elements remain)
    lea 4(%r11), %rbx
    cmp %rax, %rbx
    jg  .Ltail_loop

    # Process 4 non‑zeros with AVX2
    vmovdqu (%rcx,%r11,8), %ymm1        # load 4 column indices
    vpcmpeqd %ymm2, %ymm2, %ymm2        # set mask bits (all ones)
    vgatherqpd (%r9,%ymm1,8), %ymm2, %ymm3   # gather x[col[k..k+3]]
    vmovupd  (%r8,%r11,8), %ymm4        # load 4 values
    vmulpd   %ymm3, %ymm4, %ymm4        # val * x[col]
    vaddpd   %ymm0, %ymm4, %ymm0        # accumulate

    add $4, %r11
    jmp .Lvector_loop

.Ltail_loop:
    # Process remaining elements one by one
    cmp %rax, %r11
    jge .Lrow_done

    mov (%rcx,%r11,8), %rbx        # col[k]
    movsd (%r9,%rbx,8), %xmm1      # x[col[k]]
    mulsd (%r8,%r11,8), %xmm1      # * val[k]
    addsd %xmm1, %xmm5             # add to scalar accumulator

    inc %r11
    jmp .Ltail_loop

.Lrow_done:
    # Reduce the vector accumulator to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0     # lane‑wise add
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add, xmm0[0] = sum

    # Add the scalar (tail) accumulator
    vaddsd %xmm5, %xmm0, %xmm0

    # Store result
    movsd %xmm0, (%r10)
    jmp .Lnext_row

.Lempty_row:
    # Store 0.0 for empty row
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10)

.Lnext_row:
    # Advance to next row
    add $8, %rdx                  # rowptr pointer += sizeof(long)
    add $8, %r10                  # y pointer += sizeof(double)
    dec %rdi                      # remaining rows--
    jmp .Louter

.Ldone:
    pop %rbx
    ret
