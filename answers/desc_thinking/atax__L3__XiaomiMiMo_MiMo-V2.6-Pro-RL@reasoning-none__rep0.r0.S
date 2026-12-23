.globl atax
.type  atax, @function

atax:
    # arguments:
    # rdi = m, rsi = n
    # rdx = A (m*n row-major)
    # rcx = x (n)
    # r8  = y (n)
    # r9  = tmp (m)

    push rbx

    # ---------------------------------------------------------------
    # 1) tmp = A * x
    #    for i in [0,m): tmp[i] = sum_j A[i,j]*x[j]
    #
    # Registers per outer iteration i:
    #   r10 = &A[i,0]   (row pointer)
    #   r11 = &tmp[i]
    #   r12 = &x[0]
    #   r13 = n
    # ---------------------------------------------------------------

    xor r10, r10            # row index i = 0

tmp_outer:
    cmp r10, rdi
    jge tmp_done

    # rax = &A[i,0] = A + i*n*8
    mov rax, r10
    imul rax, rsi
    lea rax, [rdx + rax*8]

    # rbx = &tmp[i]
    lea rbx, [r9 + r10*8]

    # accumulator = 0.0
    vxorpd xmm15, xmm15, xmm15

    # vector part: 4 doubles at a time
    mov r11, rsi
    mov r12, rcx
    shr r11, 2
    jz  tmp_scalar

    vxorpd xmm14, xmm14, xmm14   # 4-lane accumulator

tmp_vec:
    vmovupd ymm0, [rax]
    vmovupd ymm1, [r12]
    vmulpd  ymm0, ymm0, ymm1
    vaddpd  ymm14, ymm14, ymm0
    add rax, 32
    add r12, 32
    dec r11
    jnz tmp_vec

    # horizontal sum of ymm14 -> xmm15
    vextractf128 xmm2, ymm14, 1
    vaddpd  xmm15, xmm15, xmm2
    vaddpd  xmm15, xmm15, xmm14

tmp_scalar:
    # leftover
    mov r11, rsi
    and r11, 3
    jz tmp_store

tmp_slp:
    vmovsd xmm0, [rax]
    vmovsd xmm1, [r12]
    vmulsd xmm0, xmm0, xmm1
    vaddsd xmm15, xmm15, xmm0
    add rax, 8
    add r12, 8
    dec r11
    jnz tmp_slp

tmp_store:
    vmovsd [rbx], xmm15

    inc r10
    jmp tmp_outer

tmp_done:

    # ---------------------------------------------------------------
    # 2) y = Aᵀ * tmp
    #    for j in [0,n):
    #        acc = 0
    #        for i in [0,m): acc += A[i,j]*tmp[i]
    #        y[j] = acc
    #    Note: this forms sum_i A[i,j]*tmp[i] = (Aᵀ*tmp)[j].
    #
    # We iterate the outer loop over j, inner step 1 column at a time,
    # stepping by n doubles each iteration (column stride).
    # ---------------------------------------------------------------

    # Initialize y to 0
    mov rax, r8
    mov rcx, rsi
    vpxor xmm0, xmm0, xmm0
    # zero y with SSE stores
y_init:
    vmovupd [rax], xmm0
    add rax, 16
    sub rcx, 2
    jg y_init

    # Outer loop over rows i of A, accumulate into y:
    # for i in [0,m):
    #   ai = A[i,:]
    #   t = tmp[i]
    #   for j in [0,n): y[j] += ai[j]*t

    xor r10, r10

y_outer:
    cmp r10, rdi
    jge y_done

    # rax = &A[i,0]
    mov rax, r10
    imul rax, rsi
    lea rax, [rdx + rax*8]

    # xmm15 = tmp[i]
    vmovsd xmm15, [r9 + r10*8]
    vbroadcastsd ymm15, xmm15

    # rcx = j index counter
    xor rcx, rcx

y_vec:
    mov r11, rsi
    sub r11, rcx
    cmp r11, 4
    jl y_scalar

    vmovupd ymm0, [rax]
    vmovupd ymm1, [r8 + rcx*8]
    vmulpd  ymm0, ymm0, ymm15
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r8 + rcx*8], ymm1

    add rax, 32
    add rcx, 4
    jmp y_vec

y_scalar:
    cmp rcx, rsi
    jge y_next

y_slp:
    vmovsd xmm0, [rax]
    vmovsd xmm1, [r8 + rcx*8]
    vmulsd xmm0, xmm0, xmm15
    vaddsd xmm1, xmm1, xmm0
    vmovsd [r8 + rcx*8], xmm1
    add rax, 8
    inc rcx
    jmp y_slp

y_next:
    inc r10
    jmp y_outer

y_done:

    pop rbx
    ret
.size atax, .-atax
