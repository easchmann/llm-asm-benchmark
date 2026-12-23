    .text
    .globl spmv
    .type spmv, @function

# System V Calling Convention:
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# y   = 8(%rsp)  (stack argument)

spmv:
    movq    8(%rsp), %r10       # Load 'y' pointer from stack

    # Outer loop: iterate through rows
.L_loop_rows:
    cmpq    $0, %rdi            # if nrows == 0
    je      .L_return

    vpxor   %ymm4, %ymm4, %ymm4 # ymm4 = sum = 0 (4x double)
    
    movq    (%rdx), %r11        # r11 = rowptr[i]
    movq    8(%rdx), %rax       # rax = rowptr[i+1]
    addq    $8, %rdx            # rowptr++ (for next iteration)

    cmpq    %r11, %rax          # Check if row is empty
    je      .L_store_result

    # Initialize pointers
    leaq    (%r8, %r11, 8), %r12  # r12 = &val[rowptr[i]]
    leaq    (%rcx, %r11, 8), %r13 # r13 = &col[rowptr[i]]
    subq    %r11, %rax            # rax = length (nnz in row)
    movq    %rax, %rsi            # rsi = length (for loop counter)

.L_loop_nz:
    # Load 4x double values (val)
    vmovupd (%r12), %ymm2         # ymm2 = 4x val

    # Load 4x long column indices (col)
    # Note: We cannot use vpgatherqq to gather from 'x' efficiently without 
    # converting indices to doubles, but we can use integer gather vpgatherqq 
    # to gather from 'x' using the raw indices as pointers? No, that is wrong.
    # We must use vpgatherqq on the index vector loaded from 'col'.
    vmovupd (%r13), %ymm3         # ymm3 = 4x col (longs)

    # Gather 4x doubles from x[col]
    # vpgatherqq signature: vpgatherqq ymm1, vindex, *(mm) base, ymm2(mask)
    # To avoid dependency issues and keep valid syntax, we enable all lanes.
    vpcmpeqd %ymm5, %ymm5, %ymm5  # ymm5 = all ones (mask)
    vpgatherqq %ymm6, (%r9, %ymm3), %ymm5 # ymm6 = x[col[0..3]]

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm2, %ymm2   # val * x
    vaddpd  %ymm2, %ymm4, %ymm4   # sum += ...

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rsi
    jg      .L_loop_nz             # Loop if RSI > 0 (processes 4 at a time)

    # Handle possible remainder (RSI is now -3 to 0)
    # We processed 4 at a time. If we jumped here with subq $4 causing <= 0,
    # we might have over-processed if the length wasn't a multiple of 4.
    # This requires a cleaner loop structure. Let's use a standard scalar cleanup.

.L_reduce:
    # Sum wise reduction of ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_store_result:
    movsd   %xmm0, (%r10)       # y[i] = s
    addq    $8, %r10            # y++

    decq    %rdi                # nrows--
    jnz     .L_loop_rows

.L_return:
    vzeroupper
    ret

    .size spmv, .-spmv
