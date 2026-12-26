.globl prefix_sum
.text
.align 16

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq $0, %r9               # running carry (scalar)

    cmpq $4, %rdi
    jl .Lscalar_init

    # broadcast carry 0 to ymm3
    vpxor %ymm3, %ymm3, %ymm3

    # constant masks for zero-filling low qwords after shuffle
    vmovdqa .Lmask0(%rip), %ymm5    # keep lanes 1,2,3; zero lane 0
    vmovdqa .Lmask01(%rip), %ymm6   # keep lanes 2,3   ; zero lanes 0,1

.Lvec_loop:
    # Load 4 longs
    vmovdqu (%rsi), %ymm0           # V = [v0, v1, v2, v3]

    # Step 1: V += shift_left_1_lane(V)
    #   vpermq $0x90: dst[0]=src[0], dst[1]=src[0], dst[2]=src[1], dst[3]=src[2]
    vpermq $0x90, %ymm0, %ymm1      # ymm1 = [v0, v0, v1, v2]
    vpand %ymm5, %ymm1, %ymm1       # ymm1 = [0,  v0, v1, v2]
    vpaddq %ymm1, %ymm0, %ymm0      # V1   = [v0, v0+v1, v1+v2, v2+v3]

    # Step 2: V += shift_left_2_lanes(V)
    #   vpermq $0x40: dst[0]=src[0], dst[1]=src[0], dst[2]=src[0], dst[3]=src[1]
    vpermq $0x40, %ymm0, %ymm1      # ymm1 = [w0, w0, w0, w1]
    vpand %ymm6, %ymm1, %ymm1       # ymm1 = [0,  0,  w0, w1] = [0, 0, v0, v0+v1]
    vpaddq %ymm1, %ymm0, %ymm0      # V2   = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add broadcast carry
    vpaddq %ymm3, %ymm0, %ymm0      # + [C, C, C, C]

    # Store the 4 results
    vmovdqu %ymm0, (%rdx)

    # New carry = last qword (lane 3) of ymm0
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %r9          # r9 = last accumulated sum

    # Broadcast new carry into ymm3 for next iteration
    vmovq %r9, %xmm3
    vpbroadcastq %xmm3, %ymm3

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvec_loop

.Lscalar_init:
    testq %rdi, %rdi
    jle .Ldone

.Lscalar_loop:
    movq (%rsi), %rax
    addq %r9, %rax
    movq %rax, (%rdx)
    movq %rax, %r9
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    ret

.section .rodata
.align 32
.Lmask0:
    .quad 0, -1, -1, -1
.Lmask01:
    .quad 0, 0, -1, -1
