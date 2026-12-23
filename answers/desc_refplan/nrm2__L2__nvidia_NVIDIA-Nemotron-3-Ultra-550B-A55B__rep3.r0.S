.section .text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double*)
    # Return sqrt(sum(x[i]^2)) in xmm0

    vxorpd   %ymm0, %ymm0, %ymm0          # clear vector accumulator

    mov      %rdi, %rax                   # rax = n
    and      $-4, %rax                    # rax = n & -4 (number of elements in vector part)
    test     %rax, %rax
    jz       scalar_setup                 # if n < 4, skip vector loop

    lea      (%rsi,%rax,8), %rdx          # rdx = end pointer for vector loop (x + rax)
    # vector loop: process 4 doubles per iteration
vector_loop:
    vmovupd  (%rsi), %ymm1                # load 4 doubles (unaligned)
    vmulpd   %ymm1, %ymm1, %ymm1          # square
    vaddpd   %ymm1, %ymm0, %ymm0          # accumulate
    add      $32, %rsi                    # advance pointer by 4*8 bytes
    cmp      %rdx, %rsi
    jne      vector_loop

    # reduce ymm0 (4 lanes) to xmm0 (1 lane)
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits -> xmm1
    vaddpd   %xmm1, %xmm0, %xmm0          # add high to low (now 2 lanes)
    vhaddpd  %xmm0, %xmm0, %xmm0          # horizontal add -> low lane holds total sum

scalar_setup:
    # rax still holds vector element count (multiple of 4)
    mov      %rdi, %rcx                   # rcx = n
    sub      %rax, %rcx                   # rcx = remaining elements (0..3)
    test     %rcx, %rcx
    jz       do_sqrt

    # scalar loop for tail elements
scalar_loop:
    vmovsd   (%rsi), %xmm1                # load double
    vmulsd   %xmm1, %xmm1, %xmm1          # square
    vaddsd   %xmm1, %xmm0, %xmm0          # accumulate into low lane of xmm0
    add      $8, %rsi
    dec      %rcx
    jnz      scalar_loop

do_sqrt:
    vsqrtsd  %xmm0, %xmm0, %xmm0          # square root of low lane
    vzeroupper                            # clear upper YMM state for ABI
    ret
