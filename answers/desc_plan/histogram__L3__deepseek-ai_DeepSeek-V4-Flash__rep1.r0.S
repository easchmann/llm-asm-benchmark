.globl histogram

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r14          # r14 = n
    movq %rsi, %r13          # r13 = data pointer
    movq %rdx, %r12          # r12 = nbins (for zeroing loop)
    movq %rcx, %rbx          # rbx = hist pointer

    #----------------------------------------------------
    # Loop 1: Zero the histogram
    #----------------------------------------------------
    xorl %eax, %eax
    vpxor %ymm0, %ymm0, %ymm0

    # Vector zeroing loop (4 longs at a time) if nbins >= 4
    movq %rbx, %r15          # r15 = pointer for vector writes
    movq %r12, %rcx          # rcx = nbins (working copy)
    cmp $4, %rcx
    jl  .Lzero_tail          # if nbins < 4, skip vector loop

.Lzero_vec_loop:
    vmovdqu %ymm0, (%r15)
    addq $32, %r15
    subq $4, %rcx
    cmp $4, %rcx
    jge .Lzero_vec_loop

    # Scalar zeroing tail (if any remaining)
.Lzero_tail:
    testq %rcx, %rcx
    jz  .Lzero_done
.Lzero_scalar:
    movq $0, (%r15)
    addq $8, %r15
    decq %rcx
    jnz .Lzero_scalar
.Lzero_done:

    #----------------------------------------------------
    # Loop 2: Main counting loop (scalar)
    #----------------------------------------------------
    # r13 = data pointer
    # r14 = n
    # rbx = hist base
    xorl %r15d, %r15d        # i = 0
    testq %r14, %r14
    jz  .Lmain_done

.Lmain_loop:
    movq (%r13), %rax        # load data[i]
    leaq (%rbx,%rax,8), %r11 # address of hist[data[i]]
    incq (%r11)              # hist[data[i]]++
    addq $8, %r13            # advance data pointer
    incq %r15                # i++
    cmpq %r14, %r15          # i < n?
    jl  .Lmain_loop
.Lmain_done:

    #----------------------------------------------------
    # Epilogue: restore registers and return
    #----------------------------------------------------
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
