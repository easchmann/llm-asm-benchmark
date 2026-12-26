# lower_bound: AVX2, four queries per 256-bit "lane", lockstep binary search.
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=rdi, sorted=rsi, q=rdx, keys=rcx, idx=r8
#
# Per lane the exact scalar algorithm is reproduced:
#   lo=0; hi=n; while (lo<hi) { mid = lo + (hi-lo)/2;
#                               if (sorted[mid] < key) lo = mid+1; else hi = mid; }
# Lanes finish early and freeze (diff=0 => inactive => updates suppressed).

    .text
    .p2align 4
    .globl lower_bound
    .type  lower_bound, @function

# Registers:
#   rdi = n (kept), rsi = sorted base (kept), rbx = q & 3 (callee-saved, saved)
#   rcx = keys cursor (+32/group), r8 = idx cursor (+32/group), rdx = group counter
#   rax = scratch, r11d = mode flag (0 full group, 1 tail)
#   ymm1 = lo4   ymm2 = hi4   ymm3 = key4   ymm4 = mid4   ymm5 = val4
#   ymm6 = active ymm7 = update mask  ymm8 = ones  ymm9 = zero  ymm10/11 = tail mask

lower_bound:
    push %rbx
    mov  %rdx, %rbx                # rbx = q
    mov  %rbx, %rax
    shr  $2, %rax
    mov  %rax, %rdx                # rdx = groups = q >> 2
    and  $3, %rbx                  # rbx = tail = q & 3
    mov  $1, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm8      # ymm8 = {1,1,1,1}  (for mid+1)
    vpxor %ymm9, %ymm9, %ymm9      # ymm9 = 0
    xor  %r11d, %r11d              # full-group mode

    test %rdx, %rdx
    jz   .Ltailcheck

.Lfull:
    xor  %r11d, %r11d
    vmovdqu (%rcx), %ymm3          # key4 = keys[t..t+3]
    vpxor %ymm1, %ymm1, %ymm1      # lo4 = 0
    vmovq %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm2      # hi4 = n

.Lsearch:                          # shared lockstep search loop
    vpsubq %ymm1, %ymm2, %ymm0     # diff = hi - lo          (>= 0 per invariant)
    vpcmpgtq %ymm9, %ymm0, %ymm6   # active = (diff > 0) <=> lo < hi
    vpmovmskb %ymm6, %eax
    test %eax, %eax
    jz   .Ldone                    # all lanes finished
    vpsrlq $1, %ymm0, %ymm0        # diff / 2  (exact: diff >= 0)
    vpaddq %ymm1, %ymm0, %ymm4     # mid = lo + (hi - lo) / 2   (lo <= mid < hi)
    vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm5   # val4 = sorted[mid], mask=active
    vpcmpgtq %ymm5, %ymm3, %ymm7   # (key > val) <=> sorted[mid] < key
    vpand %ymm6, %ymm7, %ymm7      # gate with active: frozen lanes never move
    vpaddq %ymm8, %ymm4, %ymm0     # mid + 1
    vpblendvb %ymm7, %ymm0, %ymm1, %ymm1   # lo = m ? mid+1 : lo   (else: keep lo)
    vpblendvb %ymm7, %ymm2, %ymm4, %ymm2   # hi = m ? hi : mid     (FIXED: was inverted)
    jmp .Lsearch

.Ldone:
    test %r11d, %r11d
    jnz  .Ltailstore
    vmovdqu %ymm1, (%r8)           # store all four lanes (complete group)
    add  $32, %rcx
    add  $32, %r8
    dec  %rdx
    jnz  .Lfull

.Ltailcheck:
    test %rbx, %rbx                # q % 4 leftovers (1..3)
    jz   .Lout

.Ltail:
    vmovq %rbx, %xmm0
    vpbroadcastq %xmm0, %ymm0      # broadcast tail
    vmovdqu .Llidx(%rip), %ymm11   # lane indices {0,1,2,3}
    vpcmpgtq %ymm11, %ymm0, %ymm10 # M: lane i valid iff tail > i
    vpmaskmovq (%rcx), %ymm10, %ymm3   # masked key load (no read past keys[q-1])
    vpxor %ymm1, %ymm1, %ymm1          # lo4 = 0
    vmovq %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm0          # broadcast n
    vpxor %ymm2, %ymm2, %ymm2
    vpblendvb %ymm10, %ymm0, %ymm2, %ymm2  # hi4 = M ? n : 0  (invalid lanes frozen)
    mov  $1, %r11d
    jmp  .Lsearch

.Ltailstore:
    vpmaskmovq %ymm1, %ymm10, (%r8)    # masked store (no write past idx + q)

.Lout:
    vzeroupper
    pop  %rbx
    ret

    .size lower_bound, . - lower_bound

    # 32-byte constant: per-lane indices used to build the tail validity mask
    .section .rodata
    .p2align 5
.Llidx:
    .quad 0, 1, 2, 3

    .section .note.GNU-stack, "", @progbits
