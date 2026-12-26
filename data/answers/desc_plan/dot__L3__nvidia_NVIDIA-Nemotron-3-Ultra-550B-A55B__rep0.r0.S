.section .text
.globl dot
.type dot, @function
dot:
    # Arguments: n in %rdi, x in %rsi, y in %rdx
    # Return: sum in %xmm0

    # Compute vector loop count (n/4) and remainder (n%4)
    mov     %rdi, %rcx
    shr     $2, %rcx                # %rcx = n / 4
    mov     %rdi, %r8
    and     $3, %r8                 # %r8 = n % 4

    # Zero the vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    test    %rcx, %rcx
    jz      .Lremainder
.Lvector_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $32, %rsi               # advance x pointer (4*8)
    add     $32, %rdx               # advance y pointer
    dec     %rcx
    jnz     .Lvector_loop

    # Horizontal reduction of YMM0 to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd   %xmm1, %xmm0, %xmm0    # add low and high halves
    vpermilpd $1, %xmm0, %xmm1      # swap the two doubles in xmm0
    vaddsd   %xmm1, %xmm0, %xmm0    # final scalar sum

    # Remainder loop: process 1-3 remaining elements
.Lremainder:
    test    %r8, %r8
    jz      .Ldone
.Lremainder_loop:
    movsd   (%rsi), %xmm1           # load x[i]
    movsd   (%rdx), %xmm2           # load y[i]
    mulsd   %xmm2, %xmm1            # x[i] * y[i]
    addsd   %xmm1, %xmm0            # accumulate
    add     $8, %rsi                # advance pointers
    add     $8, %rdx
    dec     %r8
    jnz     .Lremainder_loop

.Ldone:
    ret
.size dot, .-dot
