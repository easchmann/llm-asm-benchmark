.text
.globl dot
.type dot, @function

dot:
    # Clear the 256-bit accumulator (four partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0

    # rax = n & -4  (number of elements processed by the vector loop)
    mov     %rdi, %rax
    and     $-4, %rax

    # rcx = element index i, starting at 0
    xor     %rcx, %rcx

    # Vector loop: process 4 doubles per iteration
    test    %rax, %rax
    jz      1f                      # skip if n < 4

vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %rcx                # i += 4
    cmp     %rax, %rcx
    jne     vector_loop

1:
    # Horizontal reduction of the four partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add upper to lower (two sums left)
    vhaddpd %xmm0, %xmm0, %xmm0     # add the two remaining lanes -> low 64 bits of xmm0

    # Scalar loop for the remaining n % 4 elements
    cmp     %rdi, %rcx              # compare i with n
    jge     2f                      # done if i >= n

scalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1   # multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into low 64 bits of xmm0
    inc     %rcx
    cmp     %rdi, %rcx
    jne     scalar_loop

2:
    vzeroupper                      # clear upper halves of YMM registers
    ret
