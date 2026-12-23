    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xor    %eax, %eax
    mov    %rdi, %rcx          # rcx = i (loop counter)
    mov    %rdi, %rax
    and    $-4, %rax           # rax = n & ~3 (number of elements for vector loop)

    vxorpd %ymm0, %ymm0, %ymm0 # clear vector accumulator

    # Vector loop: i = 0 to rax-1, step 4
    xor    %ecx, %ecx
    test   %rax, %rax
    jz     .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add    $4, %rcx
    cmp    %rcx, %rax
    jne    .L_vector_loop

    # Reduce ymm0 to xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.L_scalar_loop:
    # rcx is already at rax (if vector loop ran) or 0 if not
    cmp    %rdi, %rcx
    jge    .L_done
.L_scalar_iter:
    movsd  (%rsi,%rcx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    cmp    %rdi, %rcx
    jl     .L_scalar_iter

.L_done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
