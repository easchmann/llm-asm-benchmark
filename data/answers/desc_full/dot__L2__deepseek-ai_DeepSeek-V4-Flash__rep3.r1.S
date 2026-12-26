.globl dot
.text

dot:
    # System V: rdi = n, rsi = x, rdx = y
    vxorpd  %xmm0, %xmm0, %xmm0       # scalar accumulator = 0

    # If n < 4, just do scalar loop
    mov     %rdi, %rcx                 # n
    shr     $2, %rcx                   # n / 4 (number of 4-element chunks)
    je      .Lscalar_loop              # if n < 4, go to scalar loop

    # Process vector chunks of 4 elements
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
.Lvector_loop:
    vmovupd (%rsi), %ymm1              # load 4 x[i]
    vmovupd (%rdx), %ymm2              # load 4 y[i]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += x[i] * y[i]
    add     $32, %rsi                  # advance x by 4 doubles
    add     $32, %rdx                  # advance y by 4 doubles
    dec     %rcx
    jne     .Lvector_loop

    # Reduce vector accumulator to scalar, but also save it for later
    vextractf128 $1, %ymm0, %xmm1      # get high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0        # low 2 + high 2
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add to get single value
    vzeroupper                          # clear upper ymm state

    # Handle remaining elements (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx                   # n mod 4

.Lscalar_loop:
    test    %rcx, %rcx
    je      .Ldone
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
