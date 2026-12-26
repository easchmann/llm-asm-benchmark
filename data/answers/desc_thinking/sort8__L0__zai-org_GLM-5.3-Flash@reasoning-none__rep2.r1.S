# =====================================================================
#  sort8.S -- GNU assembler, AT&T syntax, x86-64 Linux / SysV ABI, AVX2
#
#      void sort8(long n, long *a)
#          rdi = n  (positive multiple of 8)
#          rsi = a  (input/output array of 64-bit signed integers)
#
#  Sorts every block of 8 consecutive elements of a[] into ascending
#  order, in place, applying the prescribed 19-comparator sorting
#  network NET[19][2].
#
#  Per block, register A (256-bit) holds elements 0..3 and register B
#  holds elements 4..7, one qword per lane.  A comparator {i,j} places
#  min on i and max on j (signed 64-bit), implemented with vpcmpgtq +
#  vblendvpd; lane routing uses vpshufd / vpermq / vpblendd.  Disjoint
#  comparators of the original NET sequence are applied simultaneously
#  (they commute); group order follows the NET order:
#
#      G1: {0,1}{2,3}{4,5}{6,7}      G4: {0,4}{3,7}{1,5}{2,6}
#      G2: {0,2}{1,3}{4,6}{5,7}      G5: {1,4}{3,6}
#      G3: {1,2}{5,6}                G6: {2,4}{3,5}   G7: {3,4}
#
#  Uses ymm0..ymm6, rax, rsi, rflags.  No calls, no stack, no AVX-512.
# =====================================================================

        .text
        .p2align 4
        .globl  sort8
        .type   sort8, @function

sort8:
        lea     (%rsi,%rdi,8), %rax     # rax = a + n elements = one past end
        cmp     %rax, %rsi
        je      .Ldone                  # defensive: n == 0 -> nothing to do

        .p2align 4
.Lgroup:
        vmovdqu (%rsi), %ymm0           # A = current v[0..3]
        vmovdqu 32(%rsi), %ymm1         # B = current v[4..7]

        # ---- G1: {0,1}+{2,3} in A ------------------------------------------
        vpshufd $0xB1, %ymm0, %ymm2             # x = [a1 a0 a3 a2]
        vpcmpgtq %ymm2, %ymm0, %ymm4            # msk = (A > x) per qword lane
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm5    # per-lane minima
        vblendvpd %ymm4, %ymm0, %ymm2, %ymm6    # per-lane maxima
        vpblendd $0xCC, %ymm6, %ymm5, %ymm0     # A = [m01 M01 m23 M23]

        # ---- G2: {0,2}+{1,3} in A (cross-lane rotation in ymm) --------------
        vpermq  $0x4E, %ymm0, %ymm2             # x = [a2 a3 a0 a1]
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
        vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm0     # A = [m02 m13 M02 M13]

        # ---- G3: {1,2} in A -------------------------------------------------
        vpermq  $0xD8, %ymm0, %ymm2             # x = [a0 a2 a1 a3]
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
        vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm0     # A = [a0 m12 M12 a3]

        # ---- G1: {4,5}+{6,7} in B -------------------------------------------
        vpshufd $0xB1, %ymm1, %ymm2             # x = [b1 b0 b3 b2]
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm5
        vblendvpd %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0xCC, %ymm6, %ymm5, %ymm1     # B = [m45 M45 m67 M67]

        # ---- G2: {4,6}+{5,7} in B (cross-lane rotation in ymm) --------------
        vpermq  $0x4E, %ymm1, %ymm2             # x = [b2 b3 b0 b1]
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm5
        vblendvpd %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm1     # B = [m46 m57 M46 M57]

        # ---- G3: {5,6} in B -------------------------------------------------
        vpermq  $0xD8, %ymm1, %ymm2             # x = [b0 b2 b1 b3]
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm5
        vblendvpd %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm1     # B = [b4 m56 M56 b7]

        # ---- G4: {0,4}{1,5}{2,6}{3,7} : lane-wise min/max of A and B --------
        vpcmpgtq %ymm1, %ymm0, %ymm4            # msk = (A > B), element-wise
        vblendvpd %ymm4, %ymm1, %ymm0, %ymm2    # A := min(A,B) (now in ymm2)
        vblendvpd %ymm4, %ymm0, %ymm1, %ymm1    # B := max(A,B)

        # ---- G5: {1,4} + {3,6} ----------------------------------------------
        vpermq  $0xC4, %ymm2, %ymm0             # x = [a0 a1 a0 a3] (lane1=a1=v1, lane3=a3=v3)
        vpermq  $0x80, %ymm1, %ymm3             # y = [b0 b0 b0 b2] (lane1=b0=v4, lane3=b2=v6)
        vpcmpgtq %ymm3, %ymm0, %ymm4            # lane1: cmp {1,4};  lane3: cmp {3,6}
        vblendvpd %ymm4, %ymm3, %ymm0, %ymm5    # minima in lanes 1 and 3
        vblendvpd %ymm4, %ymm0, %ymm3, %ymm6    # maxima in lanes 1 and 3
        vpblendd $0xCC, %ymm5, %ymm2, %ymm2     # A[1]:=min(1,4)  A[3]:=min(3,6)
        vpermq  $0x31, %ymm6, %ymm5             # [ max(1,4) . max(3,6) . ]
        vpblendd $0x33, %ymm5, %ymm1, %ymm1     # B[0]:=max(1,4) (v[4]); B[2]:=max(3,6) (v[6])

        # ---- G6: {2,4} + {3,5} ----------------------------------------------
        vpermq  $0xE0, %ymm2, %ymm0             # x = [a0 a0 a2 a3] (lane2=a2=v2, lane3=a3=v3)
        vpermq  $0x40, %ymm1, %ymm3             # y = [b0 b0 b0 b1] (lane2=b0=v4, lane3=b1=v5)
        vpcmpgtq %ymm3, %ymm0, %ymm4            # lane2: cmp {2,4};  lane3: cmp {3,5}
        vblendvpd %ymm4, %ymm3, %ymm0, %ymm5    # minima in lanes 2 and 3
        vblendvpd %ymm4, %ymm0, %ymm3, %ymm6    # maxima in lanes 2 and 3
        vpblendd $0xF0, %ymm5, %ymm2, %ymm2     # A[2]:=min(2,4)  A[3]:=min(3,5)
        vpermq  $0x0E, %ymm6, %ymm5             # [ max(2,4) max(3,5) . . ]
        vpblendd $0x0F, %ymm5, %ymm1, %ymm1     # B[0]:=max(2,4) (v[4]); B[1]:=max(3,5) (v[5])

        # ---- G7: {3,4} ------------------------------------------------------
        vpermq  $0xFF, %ymm2, %ymm0             # x = current v[3] in every lane
        vpermq  $0x00, %ymm1, %ymm3             # y = current v[4] in every lane
        vpcmpgtq %ymm3, %ymm0, %ymm4
        vblendvpd %ymm4, %ymm3, %ymm0, %ymm5    # min(v[3], v[4])
        vblendvpd %ymm4, %ymm0, %ymm3, %ymm6    # max(v[3], v[4])
        vpblendd $0xC0, %ymm5, %ymm2, %ymm2     # A[3] := min
        vpblendd $0x03, %ymm6, %ymm1, %ymm1     # B[0] := max

        vmovdqu %ymm2, (%rsi)                   # store v[0..3]
        vmovdqu %ymm1, 32(%rsi)                 # store v[4..7]

        add     $64, %rsi                       # advance to next block of 8
        cmp     %rax, %rsi
        jne     .Lgroup

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
