# prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
# Uses AVX2: processes 4 elements per block.
#   For a block of 4 loaded values v0..v3:
#     p1[i] = v[i] + v[i-1]  (with v[-1] = 0)   -> 4-wide pairwise add
#     p2[i] = p1[i] + p1[i-2] (with p1[-1..-2]=0) -> full 4-lane inclusive scan
#     out   = p2 + broadcast(running total), new total = lane 3 of result
# Remainder (n mod 4) handled with a scalar loop.

    .section .rodata
    .align 32
.Lmask1:
    .quad 0                    # zero lane 0
    .quad -1                   # keep lanes 1..3
    .quad -1
    .quad -1
.Lmask2:
    .quad 0                    # zero lanes 0,1
    .quad 0
    .quad -1                   # keep lanes 2,3
    .quad -1

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rcx = number of full 4-element blocks
    mov    rcx, rdi
    shr    rcx, 2
    # edi = tail element count (n & 3)
    and    edi, 3

    # carry/running-total vector: all lanes equal to running total; start at 0
    vpxor  xmm4, xmm4, xmm4

    # load shuffle masks once
    vmovdqa ymm3, [rip+.Lmask1]
    vmovdqa ymm5, [rip+.Lmask2]

    test   rcx, rcx
    jz     .Ltail

.Lvec_loop:
    vmovdqu ymm0, [rsi]              # v = a[i..i+3]

    # --- step 1: p1[i] = v[i] + v[i-1], v[-1] treated as 0 ---
    vpermq  ymm1, ymm0, 0x93         # rotate lanes down by 1: [v3,v0,v1,v2]
    vpand   ymm1, ymm1, ymm3         # zero lane 0 -> [0,v0,v1,v2]
    vpaddq  ymm2, ymm0, ymm1         # p1 = [v0, v0+v1, v1+v2, v2+v3]

    # --- step 2: p2[i] = p1[i] + p1[i-2], p1[-1..-2] treated as 0 ---
    vpermq  ymm1, ymm2, 0x40         # lanes2,3 <- p1[0],p1[1]; lanes0,1 junk
    vpand   ymm1, ymm1, ymm5         # zero lanes 0,1 -> [0,0,p1[0],p1[1]]
    vpaddq  ymm2, ymm2, ymm1         # p2 = [v0, v0+v1, v0+..+v2, v0+..+v3]

    # --- add running total from previous blocks, store ---
    vpaddq  ymm2, ymm2, ymm4
    vmovdqu [rdx], ymm2

    # --- new running total = lane 3 of result, broadcast to all lanes ---
    vpermq  ymm4, ymm2, 0xFF

    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvec_loop

.Ltail:
    # extract scalar running total (low qword of the broadcast carry vector)
    vextracti128 xmm0, ymm4, 0
    vmovq   rax, xmm0

    test    edi, edi
    jz      .Ldone
.Lscalar:
    add     rax, [rsi]               # total += a[i]
    mov     [rdx], rax               # out[i] = total (inclusive prefix)
    add     rsi, 8
    add     rdx, 8
    dec     edi
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
