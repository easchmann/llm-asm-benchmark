    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y pointer from stack (at 8(%rsp) after pushes)
    movq    8(%rsp), %r8

    # Move pointers to callee-saved registers
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8, %r15           # val

    # Keep nrows in %rsi, x in %r9, y in %r8 (already loaded)

    # Initialize row counter
    xorl    %r12d, %r12d        # i = 0

.Louter_loop:
    # Check if i < nrows
    cmpq    %rsi, %r12
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%r12,8), %rbx     # start = rowptr[i]
    movq    %r12, %rax
    incq    %rax
    movq    (%r13,%rax,8), %r11     # end = rowptr[i+1]

    # Check for empty row
    cmpq    %r11, %rbx
    jae     .Lempty_row

    # Set up vector accumulator (ymm0 = 0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 at a time if possible
    movq    %r11, %rdi
    subq    $3, %rdi                # end - 3
    cmpq    %rdi, %rbx
    jge     .Lvector_done

.Lvector_loop:
    # Load 4 column indices into ymm1 as 4 x 64-bit integers
    vmovdqu (%r14,%rbx,8), %ymm1

    # Gather x[col[k..k+3]] into ymm2 (mask = all ones, scale = 8)
    vpcmpeqd %ymm4, %ymm4, %ymm4   # all-ones mask (for 32-bit lanes)
    vgatherdpd %ymm4, (%r9,%ymm1,8), %ymm2

    # Load 4 val values
    vmovupd (%r15,%rbx,8), %ymm3

    # Accumulate: ymm0 += ymm3 * ymm2
    vfmadd231pd %ymm3, %ymm2, %ymm0

    # Advance k by 4
    addq    $4, %rbx

    # Check if still have at least 4 elements left
    cmpq    %rdi, %rbx
    jl      .Lvector_loop

.Lvector_done:
    # Reduce ymm0 to scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar tail: process remaining 0-3 elements
.Lscalar_tail:
    cmpq    %r11, %rbx
    jge     .Lstore_result

.Lscalar_iter:
    movq    (%r14,%rbx,8), %rax     # col[k]
    movsd   (%r9,%rax,8), %xmm1     # x[col[k]]
    mulsd   (%r15,%rbx,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # accumulate
    incq    %rbx
    cmpq    %r11, %rbx
    jl      .Lscalar_iter

.Lstore_result:
    # Store result to y[i]
    movsd   %xmm0, (%r8,%r12,8)
    jmp     .Lnext_row

.Lempty_row:
    # Store 0.0 to y[i]
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r8,%r12,8)

.Lnext_row:
    incq    %r12
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spmv, .-spmv
