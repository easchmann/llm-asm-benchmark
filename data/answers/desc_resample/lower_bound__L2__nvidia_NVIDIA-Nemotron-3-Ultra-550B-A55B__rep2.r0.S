.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12                    # Save callee-saved register
    movq %rdx, %r12               # R12 = q (loop counter)
.L_loop:
    testq %r12, %r12
    jz .L_done
    movq (%rcx), %r9              # Load key
    addq $8, %rcx                 # Advance keys pointer
    xorq %r10, %r10               # low = 0
    movq %rdi, %r11               # high = n
.L_bsearch:
    cmpq %r10, %r11
    jge .L_bs_done
    movq %r11, %rax
    subq %r10, %rax
    shrq $1, %rax                 # mid = low + (high - low) / 2
    addq %r10, %rax
    movq (%rsi,%rax,8), %rdx      # sorted[mid]
    cmpq %r9, %rdx
    jl .L_less
    movq %rax, %r11               # high = mid
    jmp .L_bsearch
.L_less:
    leaq 1(%rax), %r10            # low = mid + 1
    jmp .L_bsearch
.L_bs_done:
    movq %r10, (%r8)              # Store result
    addq $8, %r8                  # Advance idx pointer
    decq %r12
    jmp .L_loop
.L_done:
    popq %r12
    ret
.size lower_bound, .-lower_bound
