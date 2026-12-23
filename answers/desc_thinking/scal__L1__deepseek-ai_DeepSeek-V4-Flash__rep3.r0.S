.globl scal
.type scal, @function
.section .text

scal:
    # Input:
    #   rdi = n   (long)
    #   xmm0 = a  (double)
    #   rsi = x   (double*)

    # Function prologue
    pushq %rbp
    movq %rsp, %rbp

    # Prepare for vectorized processing
    movl %edi, %ecx        # copy n into ecx for loop control
    shrq $3, %rcx          # rcx = n / 8 (number of full 4-element AVX2 iterations)
    testq %rcx, %rcx
    jz .Lscalar_tail       # if no full vector iterations, go to scalar handling

    # vector loop: process 4 doubles at a time (2 AVX2 registers)
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]
    vbroadcastsd %xmm0, %ymm2   # ymm2 = [a, a, a, a] (second part for unrolling)

    .align 16
.Lvector_loop:
    vmovupd (%rsi), %ymm3       # load 4 doubles
    vmulpd %ymm1, %ymm3, %ymm3  # multiply by a
    vmovupd %ymm3, (%rsi)       # store back

    vmovupd 32(%rsi), %ymm4     # load next 4 doubles
    vmulpd %ymm2, %ymm4, %ymm4  # multiply by a
    vmovupd %ymm4, 32(%rsi)     # store back

    addq $64, %rsi              # advance pointer by 8 doubles
    decq %rcx
    jnz .Lvector_loop

    # Clean up vector registers
    vzeroupper

.Lscalar_tail:
    # Scalar loop for remaining elements (n % 8)
    movq %rdi, %rcx
    andq $7, %rcx               # rcx = n % 8
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    # Function epilogue
    vzeroupper
    popq %rbp
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
