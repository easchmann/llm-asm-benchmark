.text
.globl  axpy
.type   axpy, @function

axpy:
    # Inputs:
    #   rdi = n
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)

    # Prologue - not strictly needed for correctness but keep it simple
    push    %rbp
    mov     %rsp, %rbp

    # Broadcast scalar a into all lanes of ymm1 (preserve a in xmm1 for scalar path)
    vbroadcastsd    %xmm0, %ymm1

    # Compute number of vector iterations: n / 4
    mov     %rdi, %rax
    shr     $2, %rax            # rax = n / 4
    mov     %rax, %rcx          # rcx = vector count

    # Remainder (n % 4)
    and     $3, %rdi            # rdi = remainder

    # Vector loop (process 4 doubles per iteration)
    test    %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm0       # load 4 x elements
    vmulpd  %ymm1, %ymm0, %ymm0 # multiply by a (broadcast a in ymm1)
    vaddpd  (%rdx), %ymm0, %ymm0 # add y elements
    vmovupd %ymm0, (%rdx)       # store result back to y

    add     $32, %rsi           # advance x by 4 doubles
    add     $32, %rdx           # advance y by 4 doubles
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining n % 4 elements scalar
    test    %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm2       # load x[i]
    mulsd   %xmm1, %xmm2        # multiply by a (use xmm1, still holds scalar a)
    addsd   (%rdx), %xmm2       # add y[i]
    movsd   %xmm2, (%rdx)       # store y[i]

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    # Epilogue
    vzeroupper                  # clear upper YMM state
    pop     %rbp
    ret
.size   axpy, .-axpy
