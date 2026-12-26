.text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [a, a, a, a]
    movq %rdi, %rax                # rax = n
    movq %rax, %rcx
    shrq $2, %rcx                  # rcx = n / 4
    je .Lscalar_tail

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1     # *= a
    vmovupd %ymm1, (%rsi)          # store back
    addq $32, %rsi                 # next 4 doubles
    decq %rcx
    jne .Lvector_loop

.Lscalar_tail:
    movq %rdi, %rax
    andq $3, %rax                  # rax = n % 4
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rax
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
