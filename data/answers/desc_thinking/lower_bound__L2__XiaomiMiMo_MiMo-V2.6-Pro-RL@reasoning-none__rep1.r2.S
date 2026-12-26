.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 ABI arguments:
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

    mov  r12, rcx            // r12 = keys
    mov  r13, r8             // r13 = idx
    mov  r9,  rdx            // r9  = q remaining

    cmp  r9, 4
    jb   .scalar_entry

    // if keys is 32-byte aligned and q >= 4 use AVX2
    mov  rax, r12
    test rax, 31
    jnz  .scalar_entry

.vx_start:
    vmovdqu ymm10, [r12]     // ymm10 = 4 keys

    vpxor     ymm0, ymm0, ymm0           // lo = {0,0,0,0}
    vpbroadcastq ymm1, rdi               // hi = {n,n,n,n}

    vpcmpeqq ymm31, ymm31, ymm31         // all -1
    vpsrlq   ymm30, ymm31, 63            // all  1 (used as +1 constant)

.vx_bs_loop:
    vpsubq ymm2, ymm1, ymm0           // len = hi - lo
    vptest ymm2, ymm2
    jz   .vx_bs_done                  // if all lens are 0 -> done

    vpsrlq ymm3, ymm2, 5             // step = len >> 5

    vpxor     ymm4, ymm4, ymm4
    vpcmpeqq ymm5, ymm3, ymm4        // (step == 0) ? -1 : 0
    vpand    ymm5, ymm5, ymm30        // (step == 0) ?  1 : 0
    vpor     ymm3, ymm3, ymm5         // step = step | that -> max(step,1)

    vaddq ymm6, ymm0, ymm3           // probe = lo + step

    vpcmpeqq ymm7, ymm7, ymm7        // idx mask = all ones (needed for gather)
    vpgatherqq ymm8, [rsi + ymm6 * 8], ymm7  // ymm8 = sorted[probe]

    vpcmpgtq ymm9, ymm10, ymm8       // (key > sorted[probe]) ? -1 : 0

    vaddq ymm11, ymm6, ymm30         // probe+1

    // lo = (key > sorted[probe]) ? probe+1 : lo
    vpblendvb ymm0, ymm0, ymm11, ymm9

    // hi = (key > sorted[probe]) ? hi  : probe
    vpblendvb ymm1, ymm6, ymm1, ymm9

    jmp .vx_bs_loop

.vx_bs_done:
    vmovdqu [r13], ymm0
    vzeroupper

    add r12, 32
    add r13, 32
    sub r9, 4
    cmp r9, 4
    jae .vx_start

    test r9, r9
    jz  .done

.scalar_entry:
    test r9, r9
    jz   .done

.scalar:
    mov rax, [r12]           // rax = key
    mov r10, 0               // lo = 0
    mov r11, rdi             // hi = n

.scalar_bs_loop:
    mov rdx, r11
    sub rdx, r10             // rdx = len = hi - lo
    test rdx, rdx
    jz   .scalar_store

    mov rcx, rdx
    shr rcx, 5               // rcx = len >> 5
    test rcx, rcx
    mov  r8, 1
    cmovz rcx, r8            // rcx = max(len>>5, 1)

    lea r8, [r10 + rcx]      // probe = lo + step

    mov rdx, [rsi + r8*8]    // rdx = sorted[probe]

    cmp rax, rdx
    jbe .scalar_left

    // key > sorted[probe] -> lo = probe+1
    lea r10, [r8 + 1]
    jmp .scalar_bs_loop

.scalar_left:
    // key <= sorted[probe] -> hi = probe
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
