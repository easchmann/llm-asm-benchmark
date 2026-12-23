.globl nrm2
.text

# double nrm2(long n, const double *x)
# rdi = n, rsi = x
nrm2:
    # Save callee-saved registers we use
    push %rbx
    
    # Initialize accumulators for 4-lane and scalar
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator (4 doubles)
    vxorpd %xmm1, %xmm1, %xmm1    # scalar accumulator for remainder
    
    # Handle the main vectorized loop (4 doubles at a time)
    mov %rdi, %rax                # copy n
    shr $2, %rax                  # n / 4
    je .Lscalar_loop              # if no full vectors, skip
    
    # Main loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi), %ymm2         # load 4 doubles
    vmulpd %ymm2, %ymm2, %ymm2    # square each
    vaddpd %ymm2, %ymm0, %ymm0    # accumulate
    add $32, %rsi                 # advance by 4 doubles
    dec %rax
    jne .Lvector_loop
    
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0    # combine high/low 128-bit halves
    vpermilpd $0b01, %xmm0, %xmm2 # swap the two doubles
    vaddsd %xmm2, %xmm0, %xmm1    # add to scalar accumulator
    vzeroupper                    # clear ymm state for AVX

    # Handle remaining elements (n % 4)
.Lscalar_loop:
    mov %rdi, %rax                # copy n
    and $3, %rax                  # n % 4
    je .Ldone                     # if no remainder, done
    
.Lscalar_elements:
    movsd (%rsi), %xmm2           # load next double
    mulsd %xmm2, %xmm2            # square it
    addsd %xmm2, %xmm1            # add to sum
    add $8, %rsi                  # advance by 1 double
    dec %rax
    jne .Lscalar_elements
    
.Ldone:
    # Now xmm1 contains s, compute sqrt
    sqrtsd %xmm1, %xmm0
    # Result is in xmm0
    pop %rbx
    ret
