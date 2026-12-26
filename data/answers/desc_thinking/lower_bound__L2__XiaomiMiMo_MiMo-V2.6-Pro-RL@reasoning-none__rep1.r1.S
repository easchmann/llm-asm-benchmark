.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64 ABI):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13

    mov  r12, rcx            # r12 = keys base pointer
    mov  r13, r8             # r13 = idx base pointer
    mov  r9,  rdx            # r9 = q counter

    # Check if keys pointer is 32-byte aligned
    mov  rax, r12
    test rax, 31
    jnz  .scalar_start
    cmp  r9, 4
    jb   .scalar_start

.vx_start:
    # Load 4 keys
    vmovdqu ymm10, [r12]     # ymm10 = 4 keys

    # Initialize lo = 0, hi = n
    vpxor ymm0, ymm0, ymm0
    vpbroadcastq ymm1, rdi

    # Prepare constants
    vpcmpeqq ymm31, ymm31, ymm31        # ymm31 = -1
    vpsrlq   ymm30, ymm31, 63           # ymm30 = 1

.vx_bs_loop:
    # Check if any lane has len > 0
    vpsubq ymm2, ymm1, ymm0              # ymm2 = len = hi - lo
    vptest ymm2, ymm2
    jz   .vx_bs_done                     # All lanes done? vptest sets ZF if AND is 0

    # step = len >> 5
    vpsrlq ymm3, ymm2, 5
    # If step == 0, set step = 1
    vpxor  ymm4, ymm4, ymm4
    vpcmpeqq ymm5, ymm3, ymm4            # ymm5 = (step==0) ? -1 : 0
    vpand  ymm5, ymm5, ymm30            # mask & 1
    vpor   ymm3, ymm3, ymm5              # step = step | (mask?1:0)

    # probe = lo + step
    vaddq ymm6, ymm0, ymm3

    # Gather sorted[probe]
    vpcmpeqq ymm7, ymm7, ymm7            # mask = all 1s
    vpgatherqq ymm8, [rsi + ymm6 * 8], ymm7

    # Compare keys > sorted[probe]?
    vpcmpgtq ymm9, ymm10, ymm8           # mask for right move (keys > sorted[probe])

    # lo = probe + 1 if right, else lo
    vaddq ymm11, ymm6, ymm30             # probe + 1
    vpblendvb ymm0, ymm0, ymm11, ymm9    # lo = blend(lo, probe+1, mask9)

    # hi = probe if left, else hi
    vpblendvb ymm1, ymm6, ymm1, ymm9    # hi = blend(probe, hi, mask9)
    # if mask9=-1(=right): pick src3=ymm1(hi). Correct.
    # if mask9=0(=left): pick src2=ymm6(probe). Correct.

    jmp .vx_bs_loop

.vx_bs_done:
    vmovdqu [r13], ymm0                  # store results
    add r12, 32
    add r13, 32
    sub r9, 4
    cmp r9, 4
    jae .vx_start
    test r9, r9
    jz  .done

.scalar_start:
    cmp r9, 0
    je  .done

.scalar:
    mov rax, [r12]          # rax = key
    mov r10, 0              # lo = 0
    mov r11, rdi            # hi = n

.scalar_bs_loop:
    mov rdx, r11
    sub rdx, r10
    test rdx, rdx
    jz .scalar_store

    # step = len >> 5
    mov rcx, rdx
    shr rcx, 5
    mov r8, 1
    test rcx, rcx
    cmovz rcx, r8

    # probe = lo + step
    mov r8, r10
    add r8, rcx

    # val = sorted[probe]
    mov rdx, [rsi + r8*8]

    # if (key > val) -> lo = probe + 1
    # else -> hi = probe
    cmp rax, rdx
    jbe .scalar_left

    lea r10, [r8 + 1]
    jmp .scalar_bs_loop

.scalar_left:
    mov r11, r8
    jmp .scalar_bs_loop

.scalar_store:
    mov [r13], r10
    add r12, 8
    add r13, 8
    dec r9
    jnz .scalar

.done:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
