.text
.globl scal
# void scal(long n, double a, double *x)
# n in rdi, a in xmm0, x in rsi
scal:
    # Broadcast scalar a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Number of 4-element vectors = n / 4
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .Lscalar_begin       # if n < 4, skip vector loop

    # Vector loop : 4 elements at a time
.Lvec_loop:
    vmovupd (%rsi), %ymm0   # load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0  # multiply by a
    vmovupd %ymm0, (%rsi)   # store back
    addq $32, %rsi          # advance by 4 doubles
    decq %rcx
    jnz .Lvec_loop

.Lscalar_begin:
    # Handle remainder : n % 4
    movq %rdi, %rax
    andq $3, %rax
    jz .Ldone               # if no remainder, done

    movq %rax, %rcx
.Lscl_loop:
    vmovsd (%rsi), %xmm0    # load 1 double
    vmulsd %xmm1, %xmm0, %xmm0  # multiply by a
    vmovsd %xmm0, (%rsi)    # store back
    addq $8, %rsi
    decq %rcx
    jnz .Lscl_loop

.Ldone:
    vzeroupper              # clear upper YMM state
    ret
