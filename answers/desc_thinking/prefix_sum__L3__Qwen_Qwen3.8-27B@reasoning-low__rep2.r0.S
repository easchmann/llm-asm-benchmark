    .text
    .globl prefix_sum
    .type  prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# System V: rdi=n, rsi=a, rdx=out
#
# Algorithm:
#   Process 4 elements per iteration using AVX2.
#   Within each group, compute the local prefix sum via two rounds of
#   shift-and-add (shift by 1 element, then by 2 elements).
#   Add the running carry (sum of all previous groups) to each lane,
#   store, then update carry = last lane of the result.
#   Remaining 1–3 elements are handled with scalar code.

prefix_sum:
    xor     eax, eax            # carry = 0

.Lmain_loop:
    cmp     rdi, $4
    jb      .Ltail

    # Load 4 elements from a
    vmovdqu ymm0, (rsi)
    add     rsi, $32

    # Intra-group prefix sum (4 elements, 2 steps)
    # Step 1: t = v + (v << 8 bytes)
    vpsllb  $8, ymm0, ymm1
    vpaddq  ymm1, ymm0          # ymm0 = [v0, v0+v1, v1+v2, v2+v3]

    # Step 2: t = t + (t << 16 bytes)
    vpsllb  $16, ymm0, ymm1
    vpaddq  ymm1, ymm0          # ymm0 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add carry to all lanes
    vpbroadcastq ymm2, rax
    vpaddq  ymm2, ymm0

    # Store result
    vmovdqu (rdx), ymm0
    add     rdx, $32

    # Update carry = lane 3 (total sum of this group + old carry)
    vextracti128 xmm1, ymm0, 1
    vmovhisd  rax, xmm1

    sub     rdi, $4
    jmp     .Lmain_loop

.Ltail:
    test    rdi, rdi
    jz      .Ldone

.Ltail_loop:
    mov     r8, (rsi)
    add     r8, rax
    mov     (rdx), r8
    mov     rax, r8
    add     rsi, $8
    add     rdx, $8
    dec     rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
