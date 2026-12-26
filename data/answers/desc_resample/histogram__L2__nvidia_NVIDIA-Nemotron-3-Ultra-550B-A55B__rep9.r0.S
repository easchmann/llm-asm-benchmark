.section .text
.globl histogram
.type histogram, @function
histogram:
    pushq %rbx                    # Save callee-saved register

    # Zero the histogram array (hist has nbins elements)
    movq %rcx, %rbx               # rbx = hist (base pointer for zeroing)
    movq %rdx, %r9                # r9 = nbins
    xorq %rax, %rax               # rax = 0
    vxorps %ymm0, %ymm0, %ymm0    # ymm0 = 0 (32 bytes)

    cmpq $4, %r9
    jl .zero_scalar               # If nbins < 4, skip vector loop

.zero_vec_loop:
    vmovdqu %ymm0, (%rbx)         # Store 4 zeros (32 bytes)
    addq $32, %rbx                # Advance pointer by 4 elements
    subq $4, %r9                  # Decrease remaining count by 4
    cmpq $4, %r9
    jge .zero_vec_loop

.zero_scalar:
    testq %r9, %r9
    jz .zero_done
.zero_scalar_loop:
    movq %rax, (%rbx)             # Store one zero (8 bytes)
    addq $8, %rbx
    decq %r9
    jnz .zero_scalar_loop

.zero_done:
    # Main histogram computation
    testq %rdi, %rdi              # n
    jz .done                      # If n == 0, we are done

    movq %rdi, %r10               # r10 = n (loop counter)

.loop:
    movq (%rsi), %rax             # Load data[i] (index)
    incq (%rcx, %rax, 8)          # hist[index]++
    addq $8, %rsi                 # Advance data pointer
    decq %r10
    jnz .loop

.done:
    vzeroupper                    # Avoid AVX-SSE transition penalty
    popq %rbx                     # Restore callee-saved register
    ret

.size histogram, .-histogram
