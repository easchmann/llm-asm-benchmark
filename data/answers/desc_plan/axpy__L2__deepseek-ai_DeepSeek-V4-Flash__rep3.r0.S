.globl axpy
axpy:
    # System V: rdi=n, xmm0=a, rsi=x, rdx=y
    # Avoid clobbering rdi/rsi/rdx until we've saved needed values
    movq %rdi, %r10          # save original n in r10
    movq %rdi, %rcx          # rcx = n
    shrq $2, %rcx            # rcx = vector_count (n/4)
    movq %rdi, %rax
    andq $3, %rax            # rax = remainder (n%4)
    movq %rax, %r11          # save remainder in r11

    # Broadcast scalar a into ymm1 (AVX)
    vbroadcastsd %xmm0, %ymm1

    # Main AVX2 vector loop (4 doubles per iteration)
    testq %rcx, %rcx
    jz .Ltail               # if vector_count == 0, go to scalar tail

.Lvector_loop:
    vmovupd (%rsi), %ymm2   # load 4 x elements
    vmovupd (%rdx), %ymm3   # load 4 y elements
    vfmadd231pd %ymm2, %ymm1, %ymm3  # y = a*x + y
    vmovupd %ymm3, (%rdx)   # store result
    addq $32, %rsi          # advance x by 4 doubles
    addq $32, %rdx          # advance y by 4 doubles
    decq %rcx
    jnz .Lvector_loop

.Ltail:
    # Tedious scalar tail for remaining 0-3 elements
    movq %r11, %rcx         # remainder count
    testq %rcx, %rcx
    jz .Ldone               # if no remainder, done

.Lscalar_loop:
    movsd (%rsi), %xmm2     # load x element
    movsd (%rdx), %xmm3     # load y element
    mulsd %xmm0, %xmm2      # a * x
    addsd %xmm2, %xmm3      # y + a*x
    movsd %xmm3, (%rdx)     # store back to y
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper              # restore clean state (good practice)
    ret
