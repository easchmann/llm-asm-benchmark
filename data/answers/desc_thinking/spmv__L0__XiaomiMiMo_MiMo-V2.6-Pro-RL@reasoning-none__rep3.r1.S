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

    xorpd   %xmm1, %xmm1        # xmm1 = s = 0.0

    movq    (%rdx), %r11        # r11 = rowptr[i]
    movq    8(%rdx), %rax       # rax = rowptr[i+1]
    addq    $8, %rdx            # rowptr++ (for next iteration)

    cmpq    %r11, %rax          # Check if row is empty
    je      .L_store_result

    # Initialize matrix pointer (val + rowptr[i]) and reset idx counter
    leaq    (%r8, %r11, 8), %r12
    xorq    %rsi, %rsi          # rsi = offset k relative to start of row

.L_loop_nz:
    cmpq    %rsi, %rax          # if k == rowptr[i+1] (check against start + length)
    je      .L_store_result

    # Gather column indices (col[i_start + 0..3])
    vmovq   (%rcx, %rsi, 8), %xmm0
    vpinsrq $1, 8(%rcx, %rsi, 8), %xmm0, %xmm0
    vpinsrq $2, 16(%rcx, %rsi, 8), %xmm0, %xmm0
    vpinsrq $3, 24(%rcx, %rsi, 8), %xmm0, %xmm0

    # Gather values (val[i_start + 0..3])
    vmovq   (%r12, %rsi, 8), %xmm2
    vpinsrq $1, 8(%r12, %rsi, 8), %xmm2, %xmm2
    vpinsrq $2, 16(%r12, %rsi, 8), %xmm2, %xmm2
    vpinsrq $3, 24(%r12, %rsi, 8), %xmm2, %xmm2

    # Map 'long' indices (in xmm0) to 'double' addresses offsets.
    # PDEP/PEXT with mask 0xFF spreads the bytes of each 64-bit index 
    # to occupy the low bytes of each 32-bit lane, converting integer 
    # values to IEEE double representation.
    movabs  $0xFF, %rax
    pdep    %rax, %xmm0, %xmm3
    pext    %rax, %xmm3, %xmm4

    # Scale by 8 (shift exponent +3) to get byte offsets
    psllq   $3, %xmm4

    # Gather x values: Gather requires i64 vector containing double addresses.
    vpgatherqq %ymm4, (%r9), %ymm5

    # Multiply and accumulate
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    # Increment pointer and counter by 4
    addq    $4, %rsi
    jmp     .L_loop_nz

.L_store_result:
    # Reduce horizontal sum
    vextractf128 $1, %ymm1, %ymm2
    vaddpd  %xmm2, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    movsd   %xmm0, (%r10)       # y[i] = s
    addq    $8, %r10            # y++

    decq    %rdi                # nrows--
    jnz     .L_loop_rows

.L_return:
    ret

    .size spmv, .-spmv
